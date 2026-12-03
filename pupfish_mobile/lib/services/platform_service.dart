import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_service.dart';
import 'paginated_list.dart';

class PlatformService {
  final AuthService _authService = AuthService();
  String get baseUrl => ApiConfig.baseUrl;

  Future<http.Response> _authenticatedGet(Uri uri) async {
    String? token = await _authService.getToken();
    var res = await http.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    if (res.statusCode == 401) {
      final newToken = await _authService.refreshToken();
      if (newToken != null) {
        res = await http.get(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $newToken',
          },
        );
      }
    }
    return res;
  }

  Future<http.Response> _authenticatedPost(
    Uri uri,
    Map<String, dynamic> body,
  ) async {
    String? token = await _authService.getToken();
    var res = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    );

    if (res.statusCode == 401) {
      final newToken = await _authService.refreshToken();
      if (newToken != null) {
        res = await http.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $newToken',
          },
          body: jsonEncode(body),
        );
      }
    }
    return res;
  }

  Future<http.Response> _authenticatedDelete(Uri uri) async {
    final token = await _authService.getToken();
    var response = await http.delete(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 401) {
      final newToken = await _authService.refreshToken();
      if (newToken != null) {
        response = await http.delete(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $newToken',
          },
        );
      }
    }
    return response;
  }

  // --- SŁOWNIK PLATFORM (publiczny) ---

  Future<List<dynamic>> getPlatforms() async {
    return fetchPaginatedList(Uri.parse('$baseUrl/platforms/'), http.get);
  }

  // --- PLATFORMY UŻYTKOWNIKA ---

  Future<List<dynamic>> getUserPlatforms() async {
    return fetchPaginatedList(
      Uri.parse('$baseUrl/user-platforms/'),
      _authenticatedGet,
    );
  }

  Future<void> addUserPlatform(int platformId) async {
    final res = await _authenticatedPost(
      Uri.parse('$baseUrl/user-platforms/'),
      {'platform': platformId},
    );

    if (res.statusCode != 201) {
      throw Exception(
        'Błąd dodawania platformy: ${res.statusCode} ${res.body}',
      );
    }
  }

  Future<void> removeUserPlatform(int entryId) async {
    final res = await _authenticatedDelete(
      Uri.parse('$baseUrl/user-platforms/$entryId/'),
    );

    if (res.statusCode != 204) {
      throw Exception('Błąd usuwania platformy: ${res.statusCode}');
    }
  }
}

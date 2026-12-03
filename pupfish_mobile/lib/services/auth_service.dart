import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';

class AuthService {
  String get baseUrl => ApiConfig.baseUrl;

  Future<String?> register(
    String username,
    String email,
    String password,
  ) async {
    final res = await http.post(
      Uri.parse('$baseUrl/register/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'username': username,
        'email': email,
        'password': password,
      }),
    );
    if (res.statusCode == 201) {
      return (jsonDecode(utf8.decode(res.bodyBytes))
              as Map<String, dynamic>)['username']
          as String;
    }
    return null;
  }

  Future<bool> login(String username, String password) async {
    final res = await http.post(
      Uri.parse('$baseUrl/login/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': username, 'password': password}),
    );
    if (res.statusCode == 429) {
      final seconds = int.tryParse(res.headers['retry-after'] ?? '') ?? 300;
      throw LoginCooldownException(seconds);
    }
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('access', data['access']);
      await prefs.setString('refresh', data['refresh']);
      await prefs.setString('username', username);
      return true;
    }
    return false;
  }

  Future<String?> refreshToken() async {
    final prefs = await SharedPreferences.getInstance();
    final refresh = prefs.getString('refresh');
    if (refresh == null) return null;

    try {
      final res = await http.post(
        Uri.parse('$baseUrl/token/refresh/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refresh': refresh}),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final newAccess = data['access'] as String?;
        if (newAccess != null) {
          await prefs.setString('access', newAccess);
          if (data['refresh'] != null) {
            await prefs.setString('refresh', data['refresh']);
          }
          return newAccess;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access');
    await prefs.remove('refresh');
    await prefs.remove('username');
  }

  Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('access');
  }

  Future<String?> getUsername() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('username');
  }

  Future<void> saveUsername(String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('username', username);
  }
}

class LoginCooldownException implements Exception {
  const LoginCooldownException(this.seconds);
  final int seconds;

  @override
  String toString() =>
      'Zbyt wiele błędnych prób. Spróbuj ponownie za $seconds s.';
}

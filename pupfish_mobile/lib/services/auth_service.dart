import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import 'api_client.dart';
import 'api_error.dart';
import 'token_store.dart';

class AuthService {
  String get baseUrl => ApiConfig.baseUrl;

  Future<void> requestPasswordReset(String email) async {
    await ApiClient.instance.data(
      'POST',
      Uri.parse('$baseUrl/password-reset/'),
      body: {'email': email.trim()},
      authenticated: false,
    );
  }

  Future<String?> register(
    String username,
    String email,
    String password,
  ) async {
    final data =
        await ApiClient.instance.data(
              'POST',
              Uri.parse('$baseUrl/register/'),
              body: {
                'username': username,
                'email': email,
                'password': password,
              },
              authenticated: false,
              expectedStatus: 201,
            )
            as Map<String, dynamic>;
    return data['username'] as String;
  }

  Future<bool> login(String identifier, String password) async {
    final response = await ApiClient.instance.request(
      'POST',
      Uri.parse('$baseUrl/login/'),
      data: {'username': identifier, 'password': password},
      authenticated: false,
    );
    if (response.statusCode == 401) return false;
    if (response.statusCode == 429) {
      throw LoginCooldownException(
        int.tryParse(response.headers.value('retry-after') ?? '') ?? 300,
      );
    }
    if (response.statusCode != 200) throw ApiException.fromResponse(response);
    final data = response.data as Map<String, dynamic>;
    await TokenStore.instance.save(
      data['access'] as String,
      data['refresh'] as String,
    );
    await saveUsername(data['username'] as String? ?? identifier);
    return true;
  }

  Future<String?> refreshToken() => ApiClient.instance.refreshSession();
  Future<String?> getToken() => TokenStore.instance.access();
  Future<void> logout() async {
    await TokenStore.instance.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('username');
  }

  Future<String?> getUsername() async =>
      (await SharedPreferences.getInstance()).getString('username');
  Future<void> saveUsername(String username) async =>
      (await SharedPreferences.getInstance()).setString('username', username);
}

class LoginCooldownException extends ApiException {
  LoginCooldownException(this.seconds)
    : super(
        'Zbyt wiele błędnych prób. Spróbuj ponownie za $seconds s.',
        statusCode: 429,
        code: 'login_cooldown',
      );
  final int seconds;
}

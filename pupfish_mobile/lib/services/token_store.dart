import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A session is one secure value, so access and refresh cannot be mixed.
class TokenStore {
  TokenStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  static TokenStore instance = TokenStore();
  final FlutterSecureStorage _storage;
  Future<void>? _pending;
  int revision = 0;
  static const _key = 'pupfish.session';

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _pending == null
        ? Future<T>.sync(action)
        : _pending!.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<Map<String, dynamic>> _read() async {
    final prefs = await SharedPreferences.getInstance();
    var session = await _storage.read(key: _key);
    final oldAccess = prefs.getString('access');
    final oldRefresh = prefs.getString('refresh');
    if (session == null && (oldAccess != null || oldRefresh != null)) {
      session = jsonEncode({'access': oldAccess, 'refresh': oldRefresh});
      // Remove legacy tokens only after the secure write succeeds.
      await _storage.write(key: _key, value: session);
    }
    if (session != null) {
      await prefs.remove('access');
      await prefs.remove('refresh');
    }
    return session == null ? {} : jsonDecode(session) as Map<String, dynamic>;
  }

  Future<String?> access() =>
      _serial(() async => (await _read())['access'] as String?);
  Future<String?> refresh() =>
      _serial(() async => (await _read())['refresh'] as String?);

  Future<void> save(String access, String? refresh) {
    revision++;
    return _serial(() async {
      await _storage.write(
        key: _key,
        value: jsonEncode({'access': access, 'refresh': refresh}),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('access');
      await prefs.remove('refresh');
    });
  }

  Future<void> clear() {
    revision++;
    return _serial(() async {
      await _storage.delete(key: _key);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('access');
      await prefs.remove('refresh');
    });
  }
}

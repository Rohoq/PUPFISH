import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pupfish_mobile/services/api_error.dart';
import 'package:pupfish_mobile/services/token_store.dart';
import 'dio_test_adapter.dart';

class FailingStorage extends FlutterSecureStorage {
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw Exception('Storage failed');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'legacy token pair moves to secure storage before preferences are cleared',
    () async {
      SharedPreferences.setMockInitialValues({
        'access': 'old',
        'refresh': 'refresh',
        'username': 'player',
      });
      expect(await TokenStore.instance.access(), 'old');
      expect(await TokenStore.instance.refresh(), 'refresh');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('access'), false);
      expect(prefs.containsKey('refresh'), false);
      expect(prefs.getString('username'), 'player');
      final stored = await const FlutterSecureStorage().readAll();
      expect(jsonDecode(stored['pupfish.session']!), {
        'access': 'old',
        'refresh': 'refresh',
      });
    },
  );
  test('failed migration preserves legacy tokens for a later retry', () async {
    SharedPreferences.setMockInitialValues({
      'access': 'old',
      'refresh': 'refresh',
    });
    await expectLater(
      TokenStore(storage: FailingStorage()).access(),
      throwsException,
    );
    expect(
      (await SharedPreferences.getInstance()).getString('refresh'),
      'refresh',
    );
    expect(await TokenStore.instance.access(), 'old');
  });
  test(
    'simultaneous 401s share one refresh and preserve original mutation bodies',
    () async {
      await TokenStore.instance.save('expired', 'refresh');
      final refreshGate = Completer<void>();
      var refreshCalls = 0;
      var originalCalls = 0;
      final client = mockApiClient((request) async {
        if (request.url.path == '/api/token/refresh/') {
          refreshCalls++;
          await refreshGate.future;
          return http.Response('{"access":"new"}', 200);
        }
        expect(request.method, 'PATCH');
        expect(jsonDecode(request.body), {'rating': 9});
        if (request.headers['Authorization'] == 'Bearer expired') {
          originalCalls++;
          if (originalCalls == 3) refreshGate.complete();
          return http.Response('{}', 401);
        }
        expect(request.headers['Authorization'], 'Bearer new');
        return http.Response('{"rating":9}', 200);
      });
      final results = await Future.wait(
        List.generate(
          3,
          (i) => client.data(
            'PATCH',
            Uri.parse('https://api.invalid/api/library/$i/'),
            body: {'rating': 9},
          ),
        ),
      );
      expect(results, hasLength(3));
      expect(refreshCalls, 1);
      expect(await TokenStore.instance.access(), 'new');
    },
  );
  test(
    'failed refresh clears the session and does not retry mutations',
    () async {
      await TokenStore.instance.save('expired', 'refresh');
      var mutationCalls = 0;
      final client = mockApiClient((request) async {
        if (request.url.path == '/api/token/refresh/') {
          return http.Response('{}', 401);
        }
        mutationCalls++;
        return http.Response('{}', 401);
      });
      await expectLater(
        client.data(
          'POST',
          Uri.parse('https://api.invalid/api/library/'),
          body: {'game': 1},
        ),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
      );
      expect(mutationCalls, 1);
      expect(await TokenStore.instance.access(), isNull);
    },
  );
  test('logout wins over an in-flight successful refresh', () async {
    await TokenStore.instance.save('expired', 'refresh');
    final started = Completer<void>();
    final finish = Completer<void>();
    final client = mockApiClient((request) async {
      started.complete();
      await finish.future;
      return http.Response('{"access":"new"}', 200);
    });
    final refreshing = client.refreshSession();
    await started.future;
    await TokenStore.instance.clear();
    finish.complete();
    expect(await refreshing, isNull);
    expect(await TokenStore.instance.access(), isNull);
  });
  test('public requests never attach tokens or trigger refresh', () async {
    await TokenStore.instance.save('token', 'refresh');
    var calls = 0;
    final client = mockApiClient((request) async {
      calls++;
      expect(request.headers.containsKey('Authorization'), false);
      return http.Response('{}', 401);
    });
    expect(
      (await client.request(
        'GET',
        Uri.parse('https://api.invalid/news/'),
        authenticated: false,
      )).statusCode,
      401,
    );
    expect(calls, 1);
  });
}

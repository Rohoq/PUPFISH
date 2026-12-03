import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'dio_test_adapter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pupfish_mobile/services/auth_service.dart';
import 'package:pupfish_mobile/services/user_service.dart';

class RefreshingAuth extends AuthService {
  @override
  Future<String?> getToken() async => 'expired';
  @override
  Future<String?> refreshToken() async => 'renewed';
}

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({'access': 'access-token'}),
  );

  test('public library pagination addresses the viewed user', () async {
    final service = UserService(
      client: mockApiClient((request) async {
        expect(request.url.path, '/api/users/7/library/');
        expect(request.url.queryParameters['page'], '2');
        expect(request.headers['Authorization'], 'Bearer access-token');
        return http.Response(
          jsonEncode({
            'count': 21,
            'next': null,
            'results': [
              {'game_name': 'Ławica'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final data = await service.getLibrary(7, page: 2);
    expect(data['results'][0]['game_name'], 'Ławica');
  });

  test(
    'expired authentication retries the same mutation with refreshed token',
    () async {
      SharedPreferences.setMockInitialValues({
        'access': 'expired',
        'refresh': 'refresh-token',
      });
      var calls = 0;
      final service = UserService(
        client: mockApiClient((request) async {
          if (request.url.path == '/api/token/refresh/') {
            return http.Response('{"access":"renewed"}', 200);
          }
          calls++;
          expect(request.method, 'PATCH');
          expect(request.url.path, '/api/users/7/friendship/');
          expect(jsonDecode(request.body), {'action': 'accept'});
          expect(
            request.headers['Authorization'],
            calls == 1 ? 'Bearer expired' : 'Bearer renewed',
          );
          return http.Response(
            calls == 1 ? '{}' : '{"status":"accepted"}',
            calls == 1 ? 401 : 200,
          );
        }),
      );
      await service.acceptFriendRequest(7);
      expect(calls, 2);
    },
  );

  test('username changes persist the server returned login name', () async {
    final service = UserService(
      client: mockApiClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/users/me/');
        expect(jsonDecode(request.body), {'username': 'new_name'});
        return http.Response('{"id":1,"username":"new_name"}', 200);
      }),
    );
    await service.updateUsername(' new_name ');
    expect(await AuthService().getUsername(), 'new_name');
  });

  test('friend tabs and search encode filters and pagination', () async {
    final urls = <Uri>[];
    final service = UserService(
      client: mockApiClient((request) async {
        urls.add(request.url);
        return http.Response('{"results":[],"next":null}', 200);
      }),
    );
    await service.getFriends(tab: 'incoming', page: 2);
    await service.searchUsers('gracz + ławica', page: 3);
    expect(urls[0].queryParameters, {
      'page': '2',
      'status': 'pending',
      'direction': 'incoming',
    });
    expect(urls[1].queryParameters, {'page': '3', 'search': 'gracz + ławica'});
  });

  test('invitation creation and removal use POST and DELETE', () async {
    final methods = <String>[];
    final service = UserService(
      client: mockApiClient((request) async {
        methods.add(request.method);
        expect(request.url.path, '/api/users/7/friendship/');
        return http.Response(
          request.method == 'DELETE' ? '' : '{}',
          request.method == 'DELETE' ? 204 : 201,
        );
      }),
    );
    await service.sendFriendRequest(7);
    await service.removeFriendship(7);
    expect(methods, ['POST', 'DELETE']);
  });

  test('server validation errors preserve Polish text', () async {
    final service = UserService(
      client: mockApiClient(
        (_) async => http.Response(
          jsonEncode({
            'username': ['Ta nazwa jest już zajęta.'],
          }),
          400,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    await expectLater(
      service.updateUsername('taken'),
      throwsA(
        isA<UserServiceException>().having(
          (error) => error.message,
          'message',
          'Ta nazwa jest już zajęta.',
        ),
      ),
    );
  });
}

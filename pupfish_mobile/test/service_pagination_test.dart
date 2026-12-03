import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pupfish_mobile/services/auth_service.dart';
import 'package:pupfish_mobile/services/game_service.dart';
import 'package:pupfish_mobile/services/platform_service.dart';
import 'package:pupfish_mobile/services/post_service.dart';
import 'package:pupfish_mobile/services/paginated_list.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'access': 'token'}));

  final loaders = <String, Future<List<dynamic>> Function()>{
    'platforms': () => PlatformService().getPlatforms(),
    'user-platforms': () => PlatformService().getUserPlatforms(),
    'game-platforms': () => GameService().getGamePlatforms(gameId: 7),
    'game-comments': () => GameService().getGameComments(7),
    'post-comments': () => PostService().getPostComments(9),
  };
  for (final entry in loaders.entries) {
    test('${entry.key} loads all pages and preserves filters', () async {
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        final page = int.parse(request.url.queryParameters['page']!);
        return http.Response(
          jsonEncode({
            'results': List.generate(
              page == 1 ? 20 : 1,
              (i) => {'id': (page - 1) * 20 + i, 'name': 'Żółw'},
            ),
            // The client must not forward credentials to an arbitrary next URL.
            'next': page == 1 ? 'https://other.invalid/?page=2' : null,
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final result = await http.runWithClient(entry.value, () => client);
      expect(result, hasLength(21));
      expect(result.last['id'], 20);
      expect(result.last['name'], 'Żółw');
      expect(requests.map((uri) => uri.queryParameters['page']), ['1', '2']);
      expect(requests[0].host, requests[1].host);
      expect(requests[1].path, endsWith('/${entry.key}/'));
      if (entry.key.startsWith('game-')) {
        expect(requests[1].queryParameters['game'], '7');
      } else if (entry.key == 'post-comments') {
        expect(requests[1].queryParameters['post'], '9');
      }
    });
  }

  test(
    'failure on a later page is reported rather than silently truncating',
    () async {
      await expectLater(
        fetchPaginatedList(Uri.parse('https://api.invalid/items/'), (
          uri,
        ) async {
          return uri.queryParameters['page'] == '1'
              ? http.Response('{"results":[1],"next":"page2"}', 200)
              : http.Response('offline', 503);
        }),
        throwsException,
      );
    },
  );

  test('login cooldown includes the server wait time', () async {
    final client = MockClient(
      (_) async => http.Response('{}', 429, headers: {'retry-after': '42'}),
    );
    await http.runWithClient(() async {
      await expectLater(
        AuthService().login('player', 'wrong'),
        throwsA(
          isA<LoginCooldownException>().having((e) => e.seconds, 'seconds', 42),
        ),
      );
    }, () => client);
  });
}

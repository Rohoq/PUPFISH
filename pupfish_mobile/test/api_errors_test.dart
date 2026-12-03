import 'package:dio/dio.dart';
import 'dio_test_adapter.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pupfish_mobile/services/api_error.dart' as api;
import 'package:pupfish_mobile/services/game_service.dart';
import 'package:pupfish_mobile/screens/game_details_screen.dart';

class LibraryGameService extends GameService {
  bool member = false;
  api.ApiException? addError;
  int addCalls = 0;
  @override
  Future<bool> isInLibrary(int id) async => member;
  @override
  Future<void> addToLibrary(int id) async {
    addCalls++;
    if (addError != null) throw addError!;
    member = true;
  }

  @override
  Future<Map<String, dynamic>> getGameDetails(int id) async => {
    'id': id,
    'name': 'Test game',
  };
  @override
  Future<List<dynamic>> getGameNews(int id, {int count = 10}) async => [];
  @override
  Future<Map<String, dynamic>> getGameCommentsPage(
    int id, {
    int page = 1,
    CancelToken? cancelToken,
  }) async => {'results': [], 'next': null, 'count': 0};
  @override
  Future<List<dynamic>> getGamePlatforms({int? gameId}) async => [];
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'access': 'token'}));

  test(
    'duplicate library response exposes code and friendly message',
    () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'game': ['Ta gra jest już w Twojej bibliotece.'],
            'code': 'already_in_library',
          }),
          400,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      await withHttpMock(() async {
        await expectLater(
          GameService().addToLibrary(1),
          throwsA(
            isA<api.ApiException>()
                .having((e) => e.code, 'code', 'already_in_library')
                .having(
                  (e) => e.message,
                  'message',
                  'Ta gra jest już w Twojej bibliotece.',
                ),
          ),
        );
      }, () => client);
    },
  );

  test(
    'validation is distinct from duplicate; server internals never reach UI',
    () {
      Response<dynamic> response(dynamic data, int status) => Response(
        data: data,
        statusCode: status,
        requestOptions: RequestOptions(path: '/'),
      );
      final validation = api.ApiException.fromResponse(
        response({
          'game': ['Invalid game.'],
        }, 400),
      );
      expect(validation.code, isNull);
      expect(validation.message, 'Invalid game.');
      expect(
        api.ApiException.fromResponse(
          response('<html>secret traceback</html>', 500),
        ).message,
        isNot(contains('traceback')),
      );
      expect(
        api.apiErrorMessage(Exception('secret traceback')),
        isNot(contains('traceback')),
      );
      expect(
        api.ApiException.fromResponse(response({}, 401)).message,
        contains('Zaloguj'),
      );
      expect(
        api.ApiException.fromResponse(response({}, 403)).message,
        contains('uprawnień'),
      );
    },
  );
  test('Dio timeout and network failures have readable messages', () {
    for (final type in [
      DioExceptionType.connectionError,
      DioExceptionType.connectionTimeout,
    ]) {
      final error = api.ApiException.fromDio(
        DioException(
          requestOptions: RequestOptions(path: '/'),
          type: type,
        ),
      );
      expect(
        error.code,
        type == DioExceptionType.connectionError ? 'network' : 'timeout',
      );
      expect(error.message, isNot(contains('DioException')));
    }
  });

  Future<void> showDetails(
    WidgetTester tester,
    LibraryGameService service,
  ) async {
    tester.view.physicalSize = const Size(430, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: GameDetailsScreen(
          game: const {'id': 1, 'name': 'Test game'},
          gameService: service,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('existing library membership disables add before user clicks', (
    tester,
  ) async {
    final service = LibraryGameService()..member = true;
    await showDetails(tester, service);
    expect(find.text('W Twojej bibliotece'), findsOneWidget);
    await tester.tap(find.text('W Twojej bibliotece'));
    expect(service.addCalls, 0);
  });

  testWidgets(
    'duplicate response updates button and cannot be submitted twice',
    (tester) async {
      final service = LibraryGameService()
        ..addError = const api.ApiException(
          'Ta gra jest już w Twojej bibliotece.',
          code: 'already_in_library',
        );
      await showDetails(tester, service);
      await tester.tap(find.text('Dodaj do biblioteki'));
      await tester.pumpAndSettle();
      expect(find.text('W Twojej bibliotece'), findsOneWidget);
      expect(find.text('Ta gra jest już w Twojej bibliotece.'), findsOneWidget);
      await tester.tap(find.text('W Twojej bibliotece'));
      expect(service.addCalls, 1);
    },
  );

  testWidgets('ordinary failure keeps add available and retry can succeed', (
    tester,
  ) async {
    final service = LibraryGameService()
      ..addError = const api.ApiException('Brak połączenia z serwerem.');
    await showDetails(tester, service);
    await tester.tap(find.text('Dodaj do biblioteki'));
    await tester.pumpAndSettle();
    expect(find.text('Dodaj do biblioteki'), findsOneWidget);
    expect(find.text('Brak połączenia z serwerem.'), findsOneWidget);
    service.addError = null;
    await tester.tap(find.text('Dodaj do biblioteki'));
    await tester.pumpAndSettle();
    expect(find.text('W Twojej bibliotece'), findsOneWidget);
    expect(service.addCalls, 2);
  });
}

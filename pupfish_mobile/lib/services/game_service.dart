import 'package:dio/dio.dart';
import '../config/api_config.dart';
import 'api_client.dart';
import 'api_error.dart';
import 'paginated_list.dart';

class GameService {
  GameService({ApiClient? client}) : _client = client ?? ApiClient.instance;
  final ApiClient _client;
  String get baseUrl => ApiConfig.baseUrl;

  Future<Map<String, dynamic>> _get(
    String path, {
    Map<String, String>? query,
    CancelToken? cancelToken,
  }) async => Map<String, dynamic>.from(
    await _client.data(
      'GET',
      Uri.parse('$baseUrl/$path').replace(queryParameters: query),
      cancelToken: cancelToken,
    ),
  );
  Future<Map<String, dynamic>> getRecommendations() => _get('recommendations/');
  Future<Map<String, dynamic>> getGameDetails(int gameId) =>
      _get('games/$gameId/');
  Future<List<Map<String, dynamic>>> getTopGames() async =>
      ((await _get('games/', query: {'top': '10'}))['results'] as List)
          .cast<Map<String, dynamic>>();
  Future<Map<String, dynamic>> getGames({
    int page = 1,
    String search = '',
    String tag = '',
  }) =>
      _get(
        'games/',
        query: {
          'page': '$page',
          if (search.isNotEmpty) 'search': search,
          if (tag.isNotEmpty) 'tag': tag,
        },
      );
  Future<void> addToLibrary(int gameId) async => _client.data(
    'POST',
    Uri.parse('$baseUrl/library/'),
    body: {'game': gameId},
    expectedStatus: 201,
  );
  Future<bool> isInLibrary(int gameId) async =>
      ((await _get('library/', query: {'game': '$gameId'}))['count'] as num) >
      0;
  Future<void> updateLibraryEntry(
    int entryId,
    Map<String, dynamic> changes,
  ) async {
    if (changes.isEmpty) {
      throw ArgumentError('Podaj status lub ocenę do aktualizacji.');
    }
    await _client.data(
      'PATCH',
      Uri.parse('$baseUrl/library/$entryId/'),
      body: changes,
    );
  }

  Future<void> removeFromLibrary(int entryId) async => _client.data(
    'DELETE',
    Uri.parse('$baseUrl/library/$entryId/'),
    expectedStatus: 204,
  );

  Future<List<dynamic>> getGameNews(int gameId, {int count = 10}) async {
    try {
      final data =
          await _client.data(
                'GET',
                Uri.parse(
                  '$baseUrl/games/$gameId/news/',
                ).replace(queryParameters: {'count': '$count'}),
                authenticated: false,
              )
              as Map<String, dynamic>;
      return data['news'] as List? ?? [];
    } on ApiException catch (error) {
      if (error.statusCode == 404) return [];
      rethrow;
    }
  }

  Future<Map<String, dynamic>> getMyLibrary({int page = 1}) =>
      _get('library/', query: {'page': '$page'});
  Future<Map<String, dynamic>> getGameCommentsPage(
    int gameId, {
    int page = 1,
    CancelToken? cancelToken,
  }) => _get(
    'game-comments/',
    query: {'game': '$gameId', 'page': '$page'},
    cancelToken: cancelToken,
  );
  Future<void> addGameComment({
    required int gameId,
    required String comment,
  }) async => _client.data(
    'POST',
    Uri.parse('$baseUrl/game-comments/'),
    body: {'game': gameId, 'comment': comment},
    expectedStatus: 201,
  );
  Future<void> deleteGameComment(int commentId) async => _client.data(
    'DELETE',
    Uri.parse('$baseUrl/game-comments/$commentId/'),
    expectedStatus: 204,
  );
  Future<List<dynamic>> getGamePlatforms({int? gameId}) => fetchPaginatedList(
    Uri.parse(
      '$baseUrl/game-platforms/',
    ).replace(queryParameters: {if (gameId != null) 'game': '$gameId'}),
    _client,
    authenticated: false,
  );
}

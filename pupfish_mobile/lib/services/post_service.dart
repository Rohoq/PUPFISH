import 'package:dio/dio.dart';
import '../config/api_config.dart';
import 'api_client.dart';

class PostService {
  PostService({ApiClient? client}) : _client = client ?? ApiClient.instance;
  final ApiClient _client;
  String get baseUrl => ApiConfig.baseUrl;
  Future<Map<String, dynamic>> getPosts({int? gameId, int page = 1}) async =>
      Map<String, dynamic>.from(
        await _client.data(
          'GET',
          Uri.parse('$baseUrl/posts/').replace(
            queryParameters: {
              'page': '$page',
              if (gameId != null) 'game': '$gameId',
            },
          ),
        ),
      );
  Future<void> createPost({
    required String title,
    required String content,
    required int gameId,
  }) async => _client.data(
    'POST',
    Uri.parse('$baseUrl/posts/'),
    body: {'title': title, 'content': content, 'game': gameId},
    expectedStatus: 201,
  );
  Future<void> deletePost(int postId) async => _client.data(
    'DELETE',
    Uri.parse('$baseUrl/posts/$postId/'),
    expectedStatus: 204,
  );
  Future<Map<String, dynamic>> getPostCommentsPage(
    int postId, {
    int page = 1,
    CancelToken? cancelToken,
  }) async => Map<String, dynamic>.from(
    await _client.data(
      'GET',
      Uri.parse(
        '$baseUrl/post-comments/',
      ).replace(queryParameters: {'post': '$postId', 'page': '$page'}),
      cancelToken: cancelToken,
    ),
  );
  Future<void> addPostComment({
    required int postId,
    required String comment,
  }) async => _client.data(
    'POST',
    Uri.parse('$baseUrl/post-comments/'),
    body: {'post': postId, 'comment': comment},
    expectedStatus: 201,
  );
  Future<void> deletePostComment(int commentId) async => _client.data(
    'DELETE',
    Uri.parse('$baseUrl/post-comments/$commentId/'),
    expectedStatus: 204,
  );
}

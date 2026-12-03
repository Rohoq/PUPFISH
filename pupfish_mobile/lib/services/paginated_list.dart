import 'api_client.dart';

/// Small lookup lists (platforms) are collected; comments use lazy UI pagination.
Future<List<dynamic>> fetchPaginatedList(
  Uri endpoint,
  ApiClient client, {
  bool authenticated = true,
}) async {
  final results = <dynamic>[];
  for (var page = 1; ; page++) {
    final data = await client.data(
      'GET',
      endpoint.replace(
        queryParameters: {...endpoint.queryParameters, 'page': '$page'},
      ),
      authenticated: authenticated,
    );
    if (data is List) return [...results, ...data];
    if (data is! Map || data['results'] is! List) {
      throw const FormatException('Invalid paginated response');
    }
    results.addAll(data['results'] as List);
    if (data['next'] == null) return results;
  }
}

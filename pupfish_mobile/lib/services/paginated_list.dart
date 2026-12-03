import 'dart:convert';
import 'package:http/http.dart' as http;

/// Follow API pages while keeping requests on the original endpoint and filters.
Future<List<dynamic>> fetchPaginatedList(
  Uri endpoint,
  Future<http.Response> Function(Uri) get,
) async {
  final results = <dynamic>[];
  for (var page = 1; ; page++) {
    final response = await get(
      endpoint.replace(
        queryParameters: {...endpoint.queryParameters, 'page': '$page'},
      ),
    );
    if (response.statusCode != 200) {
      throw Exception('Błąd pobierania listy: ${response.statusCode}');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is List) {
      results.addAll(data);
      return results;
    }
    if (data is! Map<String, dynamic> || data['results'] is! List) {
      throw const FormatException('Nieprawidłowa odpowiedź listy API.');
    }
    results.addAll(data['results'] as List);
    if (data['next'] == null) return results;
  }
}

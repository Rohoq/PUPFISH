import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pupfish_mobile/services/api_client.dart';

/// Reuse request-level fixtures while exercising real Dio interceptors.
class TestAdapter implements HttpClientAdapter {
  TestAdapter(this.client);
  final http.Client client;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    final request = http.Request(options.method, options.uri);
    request.headers.addAll(
      options.headers.map((key, value) => MapEntry(key, '$value')),
    );
    if (stream != null) {
      request.bodyBytes = await stream.expand((bytes) => bytes).toList();
    } else if (options.data != null) {
      request.body = options.data is String
          ? options.data as String
          : jsonEncode(options.data);
    }
    final response = await http.Response.fromStream(await client.send(request));
    return ResponseBody.fromBytes(
      response.bodyBytes,
      response.statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        ...response.headers.map((key, value) => MapEntry(key, [value])),
      },
    );
  }

  @override
  void close({bool force = false}) => client.close();
}

ApiClient mockApiClient(
  Future<http.Response> Function(http.Request) handler, {
  Future<String?> Function()? accessToken,
  Future<String?> Function()? refreshToken,
}) {
  return ApiClient(
    dio: Dio()..httpClientAdapter = TestAdapter(MockClient(handler)),
    accessToken: accessToken,
    refreshToken: refreshToken,
  );
}

Future<T> withHttpMock<T>(
  Future<T> Function() action,
  http.Client Function() client,
) async {
  final previous = ApiClient.instance;
  ApiClient.instance = ApiClient(
    dio: Dio()..httpClientAdapter = TestAdapter(client()),
  );
  try {
    return await action();
  } finally {
    ApiClient.instance = previous;
  }
}

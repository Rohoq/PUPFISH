import 'package:dio/dio.dart';
import 'dart:convert';
import '../config/api_config.dart';
import 'api_error.dart';
import 'token_store.dart';

class ApiClient {
  ApiClient({
    Dio? dio,
    TokenStore? tokens,
    Future<String?> Function()? accessToken,
    Future<String?> Function()? refreshToken,
  }) : _dio = dio ?? Dio(),
       _tokens = tokens ?? TokenStore.instance,
       _accessOverride = accessToken,
       _refreshOverride = refreshToken {
    _dio.options.connectTimeout = const Duration(seconds: 20);
    _dio.options.sendTimeout = const Duration(seconds: 20);
    _dio.options.receiveTimeout = const Duration(seconds: 20);
    _dio.options.contentType = Headers.jsonContentType;
    _dio.options.validateStatus = (status) => status != null;
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          try {
            if (options.extra['authenticated'] == true) {
              final token = await _access();
              options.headers.remove('Authorization');
              if (token != null) {
                options.headers['Authorization'] = 'Bearer $token';
              }
            }
            handler.next(options);
          } catch (error) {
            if (error is DioException) {
              handler.reject(error);
              return;
            }
            handler.reject(DioException(requestOptions: options, error: error));
          }
        },
        onResponse: (response, handler) async {
          final options = response.requestOptions;
          if (response.statusCode != 401 ||
              options.extra['authenticated'] != true ||
              options.extra['retried'] == true) {
            handler.next(response);
            return;
          }
          try {
            var token = await _access();
            if (token == null ||
                options.headers['Authorization'] == 'Bearer $token') {
              token = await refreshSession();
            }
            if (token == null) {
              handler.next(response);
              return;
            }
            final retry = options.copyWith(
              headers: {...options.headers, 'Authorization': 'Bearer $token'},
              extra: {...options.extra, 'retried': true},
            );
            handler.resolve(await _dio.fetch<dynamic>(retry));
          } catch (error) {
            if (error is DioException) {
              handler.reject(error);
              return;
            }
            handler.reject(DioException(requestOptions: options, error: error));
          }
        },
      ),
    );
  }

  static ApiClient instance = ApiClient();
  final Dio _dio;
  final TokenStore _tokens;
  final Future<String?> Function()? _accessOverride, _refreshOverride;
  Future<String?>? _refreshing;
  Future<String?> _access() => _accessOverride?.call() ?? _tokens.access();

  Future<String?> refreshSession() {
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<String?> _refresh() async {
    if (_refreshOverride != null) return _refreshOverride();
    final revision = _tokens.revision;
    final refresh = await _tokens.refresh();
    if (refresh == null) return null;
    final response = await request(
      'POST',
      Uri.parse('${ApiConfig.baseUrl}/token/refresh/'),
      data: {'refresh': refresh},
      authenticated: false,
    );
    // Logout or a different login must win over an in-flight refresh.
    if (_tokens.revision != revision) return null;
    if (response.statusCode == 401 || response.statusCode == 400) {
      await _tokens.clear();
      return null;
    }
    if (response.statusCode != 200) throw ApiException.fromResponse(response);
    final data = response.data as Map<String, dynamic>;
    final access = data['access'] as String?;
    if (access == null) throw const FormatException('Missing access token');
    await _tokens.save(access, data['refresh'] as String? ?? refresh);
    return access;
  }

  Future<Response<dynamic>> request(
    String method,
    Uri uri, {
    Object? data,
    bool authenticated = true,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _dio.requestUri<dynamic>(
        uri,
        data: data,
        cancelToken: cancelToken,
        options: Options(
          method: method,
          extra: {'authenticated': authenticated},
        ),
      );
    } on DioException catch (error) {
      if (error.error is ApiException) throw error.error! as ApiException;
      throw ApiException.fromDio(error);
    }
  }

  Future<dynamic> data(
    String method,
    Uri uri, {
    Object? body,
    bool authenticated = true,
    int expectedStatus = 200,
    CancelToken? cancelToken,
  }) async {
    final response = await request(
      method,
      uri,
      data: body,
      authenticated: authenticated,
      cancelToken: cancelToken,
    );
    if (response.statusCode != expectedStatus) {
      throw ApiException.fromResponse(response);
    }
    final value = response.data;
    return value is String && value.isNotEmpty ? jsonDecode(value) : value;
  }
}

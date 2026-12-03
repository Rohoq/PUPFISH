import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pupfish_mobile/services/token_store.dart';
import 'package:pupfish_mobile/services/api_client.dart';
import 'dio_test_adapter.dart';

class NoNetworkImageCache extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream.error(Exception('Image unavailable in widget tests'));
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    TokenStore.instance = TokenStore();
    ApiClient.instance = mockApiClient((_) async => http.Response('{}', 503));
    CachedNetworkImageProvider.defaultCacheManager = NoNetworkImageCache();
  });
  await testMain();
}

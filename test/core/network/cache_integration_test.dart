import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio_policy_cache/dio_policy_cache.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/app/flavor/flavor_config.dart';
import 'package:tavada_eats/core/network/api_client.dart';
import 'package:tavada_eats/core/network/interceptors/auth_interceptor.dart';
import 'package:tavada_eats/core/network/mock/mock_api_interceptor.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';
import 'package:tavada_eats/core/network/mock/mock_server.dart';
import 'package:tavada_eats/features/catalog/catalog.dart';
import 'package:tavada_eats/features/catalog/data/datasources/catalog_remote_data_source.dart';
import 'package:tavada_eats/features/catalog/data/mock/catalog_mock_api.dart';
import 'package:tavada_eats/features/catalog/data/repositories/catalog_repository_impl.dart';

import '../../helpers/helpers.dart';

class _Counter extends Interceptor {
  int requests = 0;
  bool offline = false;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (offline) {
      return handler.reject(
        DioException.connectionError(requestOptions: options, reason: 'off'),
        true,
      );
    }
    requests++;
    handler.next(options);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late MockServer server;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tavada_http_cache');
    SharedPreferences.setMockInitialValues({});
    final db = MockDatabase(
      bundle: rootBundle,
      prefs: await SharedPreferences.getInstance(),
    );
    server = MockServer(FlavorConfig.prod())..addApi(CatalogMockApi(db));
  });

  tearDown(() => dir.delete(recursive: true));

  // Same cache setup as lib/core/di/injection.dart, with a real disk store.
  (CatalogRepository, _Counter, ResponseCache) build() {
    final cache = ResponseCache(persistent: FileCacheStore(dir));
    final counter = _Counter();
    final dio =
        Dio(
            BaseOptions(
              baseUrl: 'https://api.test/v1',
              headers: {
                'Accept-Language': 'en',
                AuthInterceptor.locationHeader: '6.45,3.39',
              },
            ),
          )
          ..interceptors.addAll([
            CacheInterceptor(
              cache,
              keyBuilder: const CacheKeyBuilder(
                varyHeaders: [
                  'Accept-Language',
                  AuthInterceptor.locationHeader,
                ],
              ),
            ),
            counter,
            MockApiInterceptor(server),
          ]);
    final repo = CatalogRepositoryImpl(
      CatalogRemoteDataSource(ApiClient(dio)),
    );
    return (repo, counter, cache);
  }

  test(
    'the home feed is cached, survives a restart and works offline',
    () async {
      final (repo, counter, _) = build();
      final first = (await repo.getHomeFeed()).requireValue;
      final afterFirst = counter.requests;
      expect(afterFirst, greaterThan(0));

      final second = (await repo.getHomeFeed()).requireValue;
      expect(counter.requests, afterFirst, reason: 'served from the cache');
      expect(second.sections.length, first.sections.length);

      // A fresh app start reads the same entries back from disk.
      final (restarted, restartedCounter, _) = build();
      restartedCounter.offline = true;
      final offline = (await restarted.getHomeFeed()).requireValue;
      expect(offline.sections.length, first.sections.length);
    },
  );

  test('signing out clears the cache', () async {
    final (repo, counter, cache) = build();
    await repo.getHomeFeed();
    final afterFirst = counter.requests;

    await cache.clear();
    await repo.getHomeFeed();
    expect(counter.requests, greaterThan(afterFirst));
  });
}

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dio_policy_cache/dio_policy_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tavada_eats/core/network/api_client.dart';
import 'package:tavada_eats/core/network/interceptors/auth_interceptor.dart';

/// Stands in for the server: counts hits per path and answers with the
/// count, or fails like a dropped connection while [offline].
class _FakeServer extends Interceptor {
  final Map<String, int> hits = {};
  bool offline = false;
  Completer<void>? gate;

  /// Completes when a request reaches the server.
  Completer<void> received = Completer();

  int of(String path) => hits[path] ?? 0;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!received.isCompleted) received.complete();
    await gate?.future;
    if (offline) {
      return handler.reject(
        DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        ),
        // Like a real transport error: every interceptor's onError runs.
        true,
      );
    }
    final n = hits.update(options.path, (v) => v + 1, ifAbsent: () => 1);
    handler.resolve(
      Response(requestOptions: options, statusCode: 200, data: {'data': n}),
      true,
    );
  }
}

/// Sets the headers the real auth interceptor would.
class _Headers extends Interceptor {
  String? token = 'a';
  String language = 'en';
  String? location = '6.45,3.39';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    options.headers['Accept-Language'] = language;
    if (location != null) {
      options.headers[AuthInterceptor.locationHeader] = location;
    }
    handler.next(options);
  }
}

void main() {
  late DateTime now;
  late ResponseCache cache;
  late _FakeServer server;
  late _Headers headers;
  late ApiClient api;

  setUp(() {
    now = DateTime(2026, 12, 12, 12);
    cache = ResponseCache();
    server = _FakeServer();
    headers = _Headers();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..interceptors.addAll([
        headers,
        // Same setup as lib/core/di/injection.dart.
        CacheInterceptor(
          cache,
          keyBuilder: const CacheKeyBuilder(
            varyHeaders: ['Accept-Language', AuthInterceptor.locationHeader],
          ),
          clock: () => now,
        ),
        server,
      ]);
    api = ApiClient(dio);
  });

  const policy = CachePolicy.standard;

  Future<int> get(String path, {CachePolicy? cache = policy}) =>
      api.get<int>(path, cache: cache);

  group('CacheInterceptor', () {
    test('serves a fresh copy without the network, then refetches once it '
        'is older than maxAge', () async {
      expect(await get('/feed'), 1);
      expect(await get('/feed'), 1);
      expect(server.of('/feed'), 1);

      now = now.add(const Duration(minutes: 6));
      expect(await get('/feed'), 2);
      expect(server.of('/feed'), 2);
    });

    test('requests without a policy, and writes, are never cached', () async {
      await get('/feed', cache: null);
      await get('/feed', cache: null);
      expect(server.of('/feed'), 2);
    });

    test(
      "keys by user and language: nobody gets another account's copy",
      () async {
        await get('/restaurants/mide');
        headers.token = 'b';
        await get('/restaurants/mide');
        headers.token = null;
        await get('/restaurants/mide');
        headers
          ..token = 'a'
          ..language = 'tr';
        await get('/restaurants/mide');
        expect(server.of('/restaurants/mide'), 4);

        headers.language = 'en';
        await get('/restaurants/mide');
        expect(server.of('/restaurants/mide'), 4, reason: 'user a, en: cached');
      },
    );

    test(
      'keys by delivery location: a new address gets fresh results',
      () async {
        await get('/restaurants');
        headers.location = '9.07,7.49';
        await get('/restaurants');
        expect(server.of('/restaurants'), 2);

        headers.location = '6.45,3.39';
        await get('/restaurants');
        expect(server.of('/restaurants'), 2, reason: 'first address: cached');
      },
    );

    test('query order does not matter', () async {
      await api.get<int>(
        '/search',
        query: {'q': 'rice', 'page': 1},
        cache: policy,
      );
      await api.get<int>(
        '/search',
        query: {'page': 1, 'q': 'rice'},
        cache: policy,
      );
      expect(server.of('/search'), 1);
    });

    test('offline: falls back to a stale copy within maxStale, and fails '
        'beyond it', () async {
      await get('/feed');
      now = now.add(const Duration(hours: 1));
      server.offline = true;
      expect(await get('/feed'), 1, reason: 'stale but within 7 days');

      now = now.add(const Duration(days: 8));
      await expectLater(get('/feed'), throwsA(isA<Object>()));
    });

    test(
      'forceRefresh skips the fresh copy but still stores the answer',
      () async {
        await get('/feed');
        expect(await get('/feed', cache: policy.refreshed()), 2);
        expect(await get('/feed'), 2);
        expect(server.of('/feed'), 2);
      },
    );

    test('a successful write drops volatile entries and keeps reference '
        'data', () async {
      await get('/feed');
      await get('/categories', cache: CachePolicy.reference);
      await api.post<int>('/restaurants/mide/reviews', body: {'rating': 5});

      await get('/feed');
      await get('/categories', cache: CachePolicy.reference);
      expect(server.of('/feed'), 2);
      expect(server.of('/categories'), 1);
    });

    test(
      'a response in flight when the cache is cleared is not stored',
      () async {
        server
          ..gate = Completer()
          ..received = Completer();
        final pending = get('/me/orders');
        await server.received.future;
        await cache.clear(); // sign-out while the request is out
        server.gate!.complete();
        await pending;
        server.gate = null;

        await get('/me/orders');
        expect(server.of('/me/orders'), 2);
      },
    );
  });
}

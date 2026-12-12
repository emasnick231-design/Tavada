import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tavada_eats/core/network/api_client.dart';
import 'package:tavada_eats/core/network/cache/cache_interceptor.dart';
import 'package:tavada_eats/core/network/cache/cache_policy.dart';
import 'package:tavada_eats/core/network/cache/cache_store.dart';
import 'package:tavada_eats/core/network/cache/response_cache.dart';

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

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    options.headers['Accept-Language'] = language;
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
        CacheInterceptor(cache, clock: () => now),
        server,
      ]);
    api = ApiClient(dio);
  });

  const policy = CachePolicy.catalog;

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
        expect(await get('/feed', cache: policy.refreshed(force: true)), 2);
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

  group('CacheInterceptor races and broken entries', () {
    test('a response in flight across a successful write is not stored, '
        'unless it is reference data', () async {
      server
        ..gate = Completer()
        ..received = Completer();
      final feed = get('/restaurants/mide');
      final categories = get('/categories', cache: CachePolicy.reference);
      await server.received.future;
      // The customer posts a review while both are out.
      await cache.invalidateVolatile();
      server.gate!.complete();
      await (feed, categories).wait;
      server.gate = null;

      await get('/restaurants/mide');
      await get('/categories', cache: CachePolicy.reference);
      expect(server.of('/restaurants/mide'), 2, reason: 'pre-write copy');
      expect(server.of('/categories'), 1);
    });

    String keyOf(String path) => CacheInterceptor.keyFor(
      RequestOptions(
        baseUrl: 'https://api.test',
        path: path,
        headers: {'Authorization': 'Bearer a', 'Accept-Language': 'en'},
      ),
    );

    Future<void> plant(String path, {required DateTime storedAt}) =>
        cache.write(
          CacheEntry(
            key: keyOf(path),
            statusCode: 200,
            body: '{not json',
            storedAt: storedAt,
          ),
          persist: false,
          generation: cache.generation,
        );

    test('an undecodable fresh entry goes to the network, and the answer '
        'replaces it', () async {
      await plant('/feed', storedAt: now);
      expect(await get('/feed'), 1);
      expect(await get('/feed'), 1);
      expect(server.of('/feed'), 1);
    });

    test('offline with an undecodable stale entry reports the network '
        'error instead of hanging', () async {
      await plant('/feed', storedAt: now.subtract(const Duration(hours: 1)));
      server.offline = true;
      await expectLater(
        get('/feed').timeout(const Duration(seconds: 2)),
        throwsA(isNot(isA<TimeoutException>())),
      );
    });
  });

  group('ResponseCache on disk', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('http_cache_'));
    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    CacheEntry entry(String key) => CacheEntry(
      key: key,
      statusCode: 200,
      body: '1',
      storedAt: DateTime(2026),
    );

    test('a write still on its way to disk when the cache is cleared does '
        'not come back', () async {
      final cache = ResponseCache(disk: FileCacheStore(() async => dir));
      final writing = cache.write(
        entry('me'),
        persist: true,
        generation: cache.generation,
      );
      final clearing = cache.clear(); // sign-out mid-write
      await (writing, clearing).wait;

      expect(await FileCacheStore(() async => dir).read('me'), isNull);
      expect(await cache.read('me'), isNull);
    });
  });

  group('MemoryCacheStore', () {
    CacheEntry entry(String key, {bool keep = false}) => CacheEntry(
      key: key,
      statusCode: 200,
      body: '1',
      storedAt: DateTime(2026),
      keepOnWrite: keep,
    );

    test('evicts the least recently used entry', () async {
      final store = MemoryCacheStore(maxEntries: 2);
      await store.write(entry('a'));
      await store.write(entry('b'));
      await store.read('a'); // a is now the most recent
      await store.write(entry('c'));
      expect(await store.read('b'), isNull);
      expect(await store.read('a'), isNotNull);
      expect(store.length, 2);
    });
  });

  group('FileCacheStore', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('http_cache_'));
    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    CacheEntry entry(String key, {bool keep = false}) => CacheEntry(
      key: key,
      statusCode: 200,
      body: '{"data":"$key"}',
      storedAt: DateTime(2026, 1, 1, 9),
      keepOnWrite: keep,
    );

    test(
      'round-trips, survives a new instance, and invalidates by kind',
      () async {
        final store = FileCacheStore(() async => dir);
        await store.write(entry('feed'));
        await store.write(entry('categories', keep: true));

        final reopened = FileCacheStore(() async => dir);
        final feed = await reopened.read('feed');
        expect(feed?.body, '{"data":"feed"}');
        expect(feed?.storedAt, DateTime(2026, 1, 1, 9));

        await reopened.removeVolatile();
        expect(await reopened.read('feed'), isNull);
        expect(await reopened.read('categories'), isNotNull);

        await reopened.clear();
        expect(await reopened.read('categories'), isNull);
      },
    );

    test('keeps at most maxEntries files', () async {
      final store = FileCacheStore(() async => dir, maxEntries: 3);
      for (var i = 0; i < 6; i++) {
        await store.write(entry('k$i'));
      }
      final files = dir.listSync().whereType<File>().toList();
      expect(files, hasLength(3));
    });

    test('a corrupt file is a miss, not a crash', () async {
      final store = FileCacheStore(() async => dir);
      await store.write(entry('feed'));
      for (final f in dir.listSync().whereType<File>()) {
        f.writeAsStringSync('{not json');
      }
      expect(await store.read('feed'), isNull);
    });
  });

  test('stableHash is stable and spreads', () {
    expect(stableHash('abc'), stableHash('abc'));
    expect(stableHash('abc'), isNot(stableHash('abd')));
    expect(stableHash('abc'), hasLength(16));
  });
}

import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:dio/dio.dart';
import 'package:tavada_eats/core/network/cache/cache_policy.dart';
import 'package:tavada_eats/core/network/cache/cache_store.dart';
import 'package:tavada_eats/core/network/cache/response_cache.dart';
import 'package:tavada_eats/core/network/interceptors/auth_interceptor.dart';

/// Where a response came from, in `Response.extra[CacheInterceptor.sourceKey]`.
enum CacheSource {
  /// Fresh entry, no network round trip.
  hit,

  /// Network unreachable: an older stored copy.
  stale,
}

/// HTTP response cache for GET requests that carry a [CachePolicy].
///
/// * **Fresh hit**: a stored response younger than `maxAge` is returned
///   straight away; the network is not touched.
/// * **Offline fallback**: when the network is unreachable, a stored
///   response younger than `maxStale` is returned instead of the error.
/// * **Invalidation**: any successful write (POST/PUT/PATCH/DELETE) drops
///   every entry except reference data. Writes are rare in this app and
///   ripple widely (a review changes the restaurant, its rating on the home
///   feed and in search; a new profile photo shows on reviews), so dropping
///   by resource would miss some. Correct beats clever here.
/// * **Isolation**: the key includes the language, the delivery location
///   and a hash of the access token, so one customer can never be served
///   another's response, nor a guest a signed-in one.
///
/// Must run after the auth interceptor (its headers are part of the key)
/// and before whatever sends the request.
class CacheInterceptor extends Interceptor {
  CacheInterceptor(this._cache, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final ResponseCache _cache;
  final DateTime Function() _clock;

  static const sourceKey = 'tavada.cache_source';
  static const _generationKey = 'tavada.cache_generation';
  static const _staleKey = 'tavada.cache_stale_entry';

  static CachePolicy? _policyOf(RequestOptions options) =>
      options.method == 'GET'
      ? options.extra[CachePolicy.extraKey] as CachePolicy?
      : null;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final policy = _policyOf(options);
    if (policy == null) return handler.next(options);
    try {
      options.extra[_generationKey] = _cache.generation;
      final entry = await _cache.read(keyFor(options));
      if (entry != null) {
        final age = entry.ageAt(_clock());
        if (!policy.forceRefresh && age < policy.maxAge) {
          return handler.resolve(
            _responseFrom(entry, options, CacheSource.hit),
          );
        }
        if (age < policy.maxStale) options.extra[_staleKey] = entry;
      }
    } on Object {
      // A broken cache never blocks a request: just go to the network.
    }
    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final options = response.requestOptions;
    final ok = (response.statusCode ?? 0) ~/ 100 == 2;
    try {
      if (ok && options.method != 'GET') {
        await _cache.invalidateVolatile();
      } else if (ok && options.extra[sourceKey] == null) {
        final policy = _policyOf(options);
        if (policy != null) await _store(response, policy);
      }
    } on Object {
      // Not storing is always safe.
    }
    handler.next(response);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final stale = err.requestOptions.extra[_staleKey];
    if (stale is CacheEntry && _isOffline(err)) {
      try {
        return handler.resolve(
          _responseFrom(stale, err.requestOptions, CacheSource.stale),
        );
      } on Object {
        // Dio ignores the Future of an async onError: an uncaught error
        // would leave the request pending forever. Report the real one.
      }
    }
    handler.next(err);
  }

  Future<void> _store(Response<dynamic> response, CachePolicy policy) async {
    final options = response.requestOptions;
    final generation = options.extra[_generationKey];
    if (generation is! int) return;
    await _cache.write(
      CacheEntry(
        key: keyFor(options),
        statusCode: response.statusCode ?? 200,
        body: jsonEncode(response.data),
        storedAt: _clock(),
        keepOnWrite: policy.keepOnWrite,
      ),
      persist: policy.persist,
      generation: generation,
    );
  }

  static Response<dynamic> _responseFrom(
    CacheEntry entry,
    RequestOptions options,
    CacheSource source,
  ) {
    // Decoded first: a body that fails to decode must not leave the request
    // marked as served from the cache (its network answer would not be
    // stored).
    final data = jsonDecode(entry.body);
    options.extra[sourceKey] = source;
    return Response<dynamic>(
      requestOptions: options,
      statusCode: entry.statusCode,
      data: data,
      extra: {sourceKey: source},
    );
  }

  static bool _isOffline(DioException e) => switch (e.type) {
    DioExceptionType.connectionError ||
    DioExceptionType.connectionTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.sendTimeout => true,
    DioExceptionType.unknown => e.error is SocketException,
    _ => false,
  };

  /// Cache key: the full URL with sorted query, plus every header that
  /// changes the answer.
  static String keyFor(RequestOptions options) {
    final uri = options.uri;
    final query = uri.queryParametersAll.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final headers = options.headers;
    final auth = headers['Authorization'] as String?;
    return [
      'GET ${uri.path}',
      for (final q in query) '${q.key}=${q.value.join(',')}',
      'lang=${headers['Accept-Language'] ?? ''}',
      'loc=${headers[AuthInterceptor.locationHeader] ?? ''}',
      'user=${auth == null ? 'guest' : stableHash(auth)}',
    ].join('|');
  }
}

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:tavada_eats/core/storage/secure_storage.dart';

/// Attaches the bearer token, the user's locale and the delivery location
/// (`X-Delivery-Location: lat,lng`, so the catalog and quotes match the
/// chosen address) to every request.
///
/// The token is only sent while the session is signed in, so a guest never
/// talks to the API as a previous user whose token survived (e.g. the iOS
/// Keychain outlives an uninstall). A 401 on a signed-in request ends the
/// session once via [onUnauthorized].
class AuthInterceptor extends Interceptor {
  AuthInterceptor(
    this._secureStorage, {
    required this.localeProvider,
    this.isAuthenticated,
    this.onUnauthorized,
    this.locationProvider,
  });

  static const locationHeader = 'X-Delivery-Location';

  final SecureStorage _secureStorage;
  final String Function() localeProvider;

  /// Whether a customer is signed in. `null` treats every request as
  /// signed in (tests / tools without a session).
  final bool Function()? isAuthenticated;

  /// Called once when a signed-in request is rejected with 401 (expired or
  /// revoked token, deleted account, lost keychain entry): sign out.
  final FutureOr<void> Function()? onUnauthorized;

  /// `lat,lng` of the current delivery address, if any.
  final String? Function()? locationProvider;

  Future<void>? _signingOut;

  bool get _signedIn => isAuthenticated?.call() ?? true;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      if (_signedIn) {
        final token = await _secureStorage.readAccessToken();
        if (token != null) options.headers['Authorization'] = 'Bearer $token';
      } else {
        options.headers.remove('Authorization');
      }
      options.headers['Accept-Language'] = localeProvider();
      final location = locationProvider?.call();
      if (location != null) options.headers[locationHeader] = location;
    } on Object catch (e, s) {
      // Dio ignores the Future of an async onRequest: an uncaught error
      // would leave the request pending forever.
      handler.reject(
        DioException(requestOptions: options, error: e, stackTrace: s),
        true,
      );
      return;
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    try {
      await _handleUnauthorized(err);
    } on Object {
      // The sign-out hook must never swallow the original error.
    }
    handler.next(err);
  }

  Future<void> _handleUnauthorized(DioException err) async {
    final callback = onUnauthorized;
    if (callback == null || err.response?.statusCode != 401) return;
    final request = err.requestOptions;
    // Auth endpoints answer 401 for wrong credentials: not a session issue.
    if (request.path.contains('/auth/')) return;
    if (!_signedIn) return;
    // Only when the request carried the current credentials (or none, when
    // the token is lost), so a late 401 for the previous account can't sign
    // out the next one.
    final sent = request.headers['Authorization'];
    final token = await _secureStorage.readAccessToken();
    final current = token == null ? null : 'Bearer $token';
    if (sent != current) return;
    await (_signingOut ??= Future.sync(
      callback,
    ).whenComplete(() => _signingOut = null));
  }
}

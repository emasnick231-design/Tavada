import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:tavada_eats/core/logging/app_logger.dart';

/// Keychain/Keystore-backed storage for credentials. The access token is
/// cached in memory so the auth interceptor doesn't hit a platform channel on
/// every request.
class SecureStorage {
  SecureStorage(this._storage);

  static const _accessTokenKey = 'auth.access_token';
  static const _refreshTokenKey = 'auth.refresh_token';

  final FlutterSecureStorage _storage;
  String? _accessToken;
  bool _loaded = false;

  Future<String?> readAccessToken() async {
    if (_loaded) return _accessToken;
    try {
      _accessToken = await _storage.read(key: _accessTokenKey);
      _loaded = true;
    } on Object catch (e) {
      // Transient Keychain/Keystore errors (e.g. iOS before first unlock):
      // don't cache the miss, the next request tries again.
      AppLogger.instance.warning('Reading the access token failed', e);
      return null;
    }
    return _accessToken;
  }

  Future<void> writeTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    _accessToken = accessToken;
    _loaded = true;
    await _storage.write(key: _accessTokenKey, value: accessToken);
    if (refreshToken != null) {
      await _storage.write(key: _refreshTokenKey, value: refreshToken);
    } else {
      // Never pair the new access token with the previous account's
      // refresh token.
      await _storage.delete(key: _refreshTokenKey);
    }
  }

  /// Forgets both tokens. Never throws: a failed Keychain/Keystore delete is
  /// logged (the in-memory token is gone either way).
  Future<void> clear() async {
    _accessToken = null;
    _loaded = true;
    try {
      await _storage.delete(key: _accessTokenKey);
      await _storage.delete(key: _refreshTokenKey);
    } on Object catch (e, s) {
      AppLogger.instance.error('Clearing secure storage failed', e, s);
    }
  }
}

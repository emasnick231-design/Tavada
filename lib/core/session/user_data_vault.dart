import 'dart:convert';

import 'package:tavada_eats/core/models/delivery_address.dart';
import 'package:tavada_eats/core/storage/local_storage.dart';

/// Device-local data of signed-out customers, keyed by user id.
///
/// When someone signs out, everything about them (delivery address, basket,
/// recent searches) is moved in here and removed from the app, so the next
/// person on the device starts clean. When the same customer signs in again,
/// it is moved back. Account data that lives on the server (orders, wallet,
/// rewards, support chat) reloads on its own after sign in.
class UserDataVault {
  UserDataVault(this._storage);

  final LocalStorage _storage;

  /// Accounts deleted during this launch: never stash their data again.
  final Set<String> _forgotten = {};

  static String _key(String userId, String field) => 'vault.$userId.$field';

  // ── Delivery address ──────────────────────────────────────────────────────

  DeliveryAddress? address(String userId) {
    final json = _storage.getJson(_key(userId, 'address'));
    return json == null ? null : DeliveryAddress.fromJson(json);
  }

  Future<void> saveAddress(String userId, DeliveryAddress? address) async {
    if (_forgotten.contains(userId)) return;
    if (address == null) return _storage.remove(_key(userId, 'address'));
    // Round-trip through JSON so nested models become plain maps.
    final json =
        jsonDecode(jsonEncode(address.toJson())) as Map<String, dynamic>;
    await _storage.setJson(_key(userId, 'address'), json);
  }

  // ── Basket ────────────────────────────────────────────────────────────────

  Map<String, dynamic>? basket(String userId) =>
      _storage.getJson(_key(userId, 'basket'));

  Future<void> saveBasket(String userId, Map<String, dynamic> basket) async {
    if (_forgotten.contains(userId)) return;
    final json = jsonDecode(jsonEncode(basket)) as Map<String, dynamic>;
    await _storage.setJson(_key(userId, 'basket'), json);
  }

  // ── Recent searches ───────────────────────────────────────────────────────

  List<String> recentSearches(String userId) =>
      _storage.getStringList(_key(userId, 'recent'));

  Future<void> saveRecentSearches(String userId, List<String> recent) async {
    if (_forgotten.contains(userId)) return;
    await _storage.setStringList(_key(userId, 'recent'), recent);
  }

  // ── Account deletion ──────────────────────────────────────────────────────

  /// Erases everything kept for [userId] (the account was deleted).
  Future<void> forget(String userId) async {
    _forgotten.add(userId);
    for (final field in ['address', 'basket', 'recent']) {
      await _storage.remove(_key(userId, field));
    }
  }
}

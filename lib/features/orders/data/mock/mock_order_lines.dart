import 'package:tavada_eats/core/network/mock/mock_accounts.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';
import 'package:tavada_eats/core/network/mock/mock_server.dart';

/// Server-side checks shared by the mock checkout quote and `POST /orders`:
/// the client's basket is never trusted for prices or quantities.
abstract final class MockOrderLines {
  /// Matches the quantity stepper's maximum.
  static const maxQuantity = 99;

  /// Re-prices [items] from the catalog menu of [restaurant].
  ///
  /// Returns the lines with `base_price` / option prices taken from the
  /// catalog, or a 422 response when a quantity is out of range or a dish /
  /// option isn't sold by this store (e.g. a basket kept across a menu
  /// change).
  static Future<(List<Map<String, dynamic>>, MockResponse?)> resolve(
    MockDatabase db, {
    required Map<String, dynamic> restaurant,
    required List<Map<String, dynamic>> items,
    required bool tr,
  }) async {
    final menu = await _menuOf(db, restaurant);
    final resolved = <Map<String, dynamic>>[];
    for (final item in items) {
      final quantity = item['quantity'];
      if (quantity is! num ||
          quantity != quantity.roundToDouble() ||
          quantity < 1 ||
          quantity > maxQuantity) {
        return (
          const <Map<String, dynamic>>[],
          MockResponse.validation(
            tr
                ? 'Her üründen 1 ile $maxQuantity arasında sipariş verebilirsiniz.'
                : 'You can order between 1 and $maxQuantity of each item.',
            code: 'invalid_quantity',
          ),
        );
      }
      final dish = menu[item['menu_item_id']];
      final options = (item['options'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      final pricedOptions = <Map<String, dynamic>>[];
      for (final option in options) {
        final price = dish == null ? null : _optionPrice(dish, option);
        if (price == null) break;
        pricedOptions.add({...option, 'price': price});
      }
      if (dish == null || pricedOptions.length != options.length) {
        final name = item['name'] ?? '';
        return (
          const <Map<String, dynamic>>[],
          MockResponse.validation(
            tr
                ? '$name artık bu restoranın menüsünde yok. Sepetinizi '
                      'güncelleyip tekrar deneyin.'
                : '$name is no longer on this store’s menu. Update your '
                      'basket and try again.',
            code: 'item_unavailable',
          ),
        );
      }
      resolved.add({
        ...item,
        'quantity': quantity.toInt(),
        'base_price': dish['price'],
        'options': pricedOptions,
      });
    }
    return (resolved, null);
  }

  /// Whether [userId] has never ordered before (guests count as new). Every
  /// order the user owns counts, fixture history included.
  static Future<bool> isFirstOrder(MockDatabase db, String? userId) async {
    if (userId == null) return true;
    final previous = await db.where(
      'orders',
      (o) => MockAccounts.owns(o, userId),
    );
    return previous.isEmpty;
  }

  static num? _optionPrice(
    Map<String, dynamic> dish,
    Map<String, dynamic> selected,
  ) {
    for (final group
        in (dish['option_groups'] as List? ?? const [])
            .cast<Map<String, dynamic>>()) {
      if (group['id'] != selected['group_id']) continue;
      for (final option
          in (group['options'] as List? ?? const [])
              .cast<Map<String, dynamic>>()) {
        if (option['id'] == selected['option_id']) {
          return (option['price'] as num?) ?? 0;
        }
      }
    }
    return null;
  }

  /// Dishes the store sells, by id (same rules as the catalog menu).
  static Future<Map<Object?, Map<String, dynamic>>> _menuOf(
    MockDatabase db,
    Map<String, dynamic> restaurant,
  ) async {
    final sections = (await db.collection(
      'catalog_menu',
    )).cast<Map<String, dynamic>>();
    final include = (restaurant['menu_sections'] as List?)?.cast<String>();
    final sells = (restaurant['menu_items'] as List?)?.cast<String>();
    return {
      for (final section in sections)
        if (include == null || include.contains(section['id']))
          for (final item
              in (section['items'] as List? ?? const [])
                  .cast<Map<String, dynamic>>())
            if (sells == null || sells.contains(item['id'])) item['id']: item,
    };
  }
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/core/network/mock/mock_accounts.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';
import 'package:tavada_eats/core/network/mock/mock_server.dart';
import 'package:tavada_eats/features/checkout/data/checkout_mock_api.dart';
import 'package:tavada_eats/features/orders/data/mock/orders_mock_api.dart';

/// The mock backend prices orders itself: catalog prices, valid quantities,
/// advertised offers and first-order deals based on the whole history.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = MockDatabase(
      bundle: rootBundle,
      prefs: await SharedPreferences.getInstance(),
    );
  });

  Future<MockResponse> call(
    MockApi api,
    String method,
    String path,
    String userId,
    Map<String, dynamic> body,
  ) async {
    final route = api.routes.firstWhere((r) => r.match(method, path) != null);
    return route.handler(
      MockRequest(
        method: method,
        path: path,
        query: const {},
        headers: {'Authorization': 'Bearer tk_${userId}_1'},
        body: body,
      ),
    );
  }

  // Sisi Yemi Knives: £6 delivery fee, "Free delivery" + "First order" offers.
  Map<String, dynamic> basket({num price = 7.99, num quantity = 1}) => {
    'restaurant_id': 'sisi-yemi-knives',
    'delivery_mode': 'delivery',
    'payment_method': 'card',
    'address': {'line1': '1 Test Street'},
    'items': [
      {
        'id': 'l1',
        'menu_item_id': 'puff-puff',
        'name': 'Puff Puff',
        'image_url': '',
        'quantity': quantity,
        'base_price': price,
        'options': <Object>[],
      },
    ],
  };

  Future<MockResponse> quote(String userId, Map<String, dynamic> body) =>
      call(CheckoutMockApi(db), 'POST', '/checkout/quote', userId, body);

  Map<String, dynamic> data(MockResponse res) =>
      (res.body! as Map)['data'] as Map<String, dynamic>;

  test('prices come from the catalog, not the client', () async {
    final res = await quote('u_new', basket(price: 0.01));
    expect(res.statusCode, 200);
    expect(data(res)['subtotal'], 7.99);
  });

  test('quantities below 1 or above 99 are rejected', () async {
    for (final quantity in [0, -2, 100, 1.5]) {
      final res = await quote('u_new', basket(quantity: quantity));
      expect(res.statusCode, 422, reason: 'quantity $quantity');
    }
    final placed = await call(
      OrdersMockApi(db),
      'POST',
      '/orders',
      'u_new',
      basket(quantity: -3),
    );
    expect(placed.statusCode, 422);
    expect(await db.where('orders', (o) => o['user_id'] == 'u_new'), isEmpty);
  });

  test('a dish the store does not sell is rejected', () async {
    final body = basket();
    ((body['items'] as List).single as Map)['menu_item_id'] = 'lobster';
    expect((await quote('u_new', body)).statusCode, 422);
  });

  test('an advertised free-delivery offer waives the fee', () async {
    final q = data(await quote('u_new', basket()));
    expect(q['delivery_fee'], 0);
    expect(q['original_delivery_fee'], 6);
  });

  test('the first-order deal counts the whole order history', () async {
    expect(data(await quote('u_new', basket()))['first_order_applied'], true);
    // The demo customer's fixture orders are completed, not "live".
    expect(
      data(await quote(mockDemoUserId, basket()))['first_order_applied'],
      false,
    );
  });

  test('a placed order is charged at catalog prices', () async {
    final res = await call(
      OrdersMockApi(db),
      'POST',
      '/orders',
      'u_new',
      basket(price: 0.01, quantity: 2),
    );
    expect(res.statusCode, 201);
    final order = data(res);
    expect(order['subtotal'], 15.98);
    expect(((order['items'] as List).single as Map)['base_price'], 7.99);
  });
}

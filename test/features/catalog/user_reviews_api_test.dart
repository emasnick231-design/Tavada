import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/core/network/mock/mock_accounts.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';
import 'package:tavada_eats/core/network/mock/mock_server.dart';
import 'package:tavada_eats/features/catalog/data/mock/catalog_mock_api.dart';

/// Reviews customers write in the app: stored per account by the fake
/// backend, one per store, counted in the store's rating.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const store = 'mide-lagos'; // fixture: 4.8 ★ from 105 ratings
  late MockDatabase db;
  late CatalogMockApi api;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = MockDatabase(
      bundle: rootBundle,
      prefs: await SharedPreferences.getInstance(),
    );
    api = CatalogMockApi(db);
  });

  Future<MockResponse> call(
    String method,
    String path, {
    String? userId,
    Map<String, dynamic>? body,
  }) async {
    for (final route in api.routes) {
      final params = route.match(method, path);
      if (params == null) continue;
      return route.handler(
        MockRequest(
          method: method,
          path: path,
          query: const {},
          headers: {
            if (userId != null) 'Authorization': 'Bearer tk_${userId}_1',
          },
          body: body,
          pathParams: params,
        ),
      );
    }
    throw StateError('No route for $method $path');
  }

  Map<String, dynamic> data(MockResponse res) =>
      (res.body! as Map)['data'] as Map<String, dynamic>;

  Future<MockResponse> post(String userId, int rating, [String comment = '']) =>
      call(
        'POST',
        '/restaurants/$store/reviews',
        userId: userId,
        body: {'rating': rating, 'comment': comment},
      );

  test('a review is saved to the account and counted in the rating', () async {
    final res = await post('u_tunde', 1, 'Cold and late.');
    expect(res.statusCode, 200);
    expect(data(res)['author_name'], 'Tunde B.');
    expect(data(res)['is_mine'], isTrue);

    final restaurant = data(
      await call('GET', '/restaurants/$store', userId: 'u_tunde'),
    );
    expect(restaurant['rating_count'], 106);
    expect(restaurant['rating'], closeTo((4.8 * 105 + 1) / 106, 0.05));
    expect((restaurant['my_review'] as Map)['comment'], 'Cold and late.');

    final page = data(
      await call('GET', '/restaurants/$store/reviews', userId: 'u_tunde'),
    );
    final first = (page['reviews'] as List).first as Map;
    expect(first['is_mine'], isTrue);
    expect(first['rating'], 1);
  });

  test(
    "other people see it, but not as theirs; it isn't on other stores",
    () async {
      await post('u_tunde', 5, 'Best suya in town');

      final forVanessa = data(
        await call(
          'GET',
          '/restaurants/$store/reviews',
          userId: mockDemoUserId,
        ),
      );
      final first = (forVanessa['reviews'] as List).first as Map;
      expect(first['comment'], 'Best suya in town');
      expect(first['is_mine'], isFalse);
      expect(
        data(
          await call('GET', '/restaurants/$store', userId: mockDemoUserId),
        ).containsKey('my_review'),
        isFalse,
      );

      final elsewhere = data(
        await call('GET', '/restaurants/pizza-da-vinci/reviews'),
      );
      expect(
        (elsewhere['reviews'] as List).map((r) => (r as Map)['comment']),
        isNot(contains('Best suya in town')),
      );
    },
  );

  test('writing again edits the one review; delete removes it', () async {
    await post('u_tunde', 2, 'Meh');
    await post('u_tunde', 4, 'Better second time');
    var restaurant = data(
      await call('GET', '/restaurants/$store', userId: 'u_tunde'),
    );
    expect(restaurant['rating_count'], 106);
    expect((restaurant['my_review'] as Map)['rating'], 4);

    final deleted = await call(
      'DELETE',
      '/restaurants/$store/reviews/mine',
      userId: 'u_tunde',
    );
    expect(deleted.statusCode, 204);
    restaurant = data(
      await call('GET', '/restaurants/$store', userId: 'u_tunde'),
    );
    expect(restaurant['rating_count'], 105);
    expect(restaurant.containsKey('my_review'), isFalse);
  });

  test('guests and invalid reviews are refused', () async {
    final guest = await call(
      'POST',
      '/restaurants/$store/reviews',
      body: {'rating': 5},
    );
    expect(guest.statusCode, 401);
    expect((await post('u_tunde', 0)).statusCode, 422);
    expect((await post('u_tunde', 6)).statusCode, 422);
    expect((await post('u_tunde', 5, 'x' * 501)).statusCode, 422);
  });

  test("deleting the account erases the user's reviews", () async {
    await post('u_tunde', 5, 'Lovely');
    await MockAccounts(db).delete('u_tunde');
    final page = data(await call('GET', '/restaurants/$store/reviews'));
    expect(
      (page['reviews'] as List).map((r) => (r as Map)['comment']),
      isNot(contains('Lovely')),
    );
  });
}

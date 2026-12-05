import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';
import 'package:tavada_eats/core/network/mock/mock_server.dart';
import 'package:tavada_eats/features/profile/data/mock/profile_mock_api.dart';

/// Wallet activity is ordered by when things happened, whatever offset the
/// timestamps were written with (review-5 #5).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('history is sorted by instant, not by timestamp text', () async {
    SharedPreferences.setMockInitialValues({});
    final db = MockDatabase(
      bundle: rootBundle,
      prefs: await SharedPreferences.getInstance(),
    );
    final api = ProfileMockApi(db);
    await db.replaceCollection('wallet_transactions', [
      // 10:00 in Lagos = 09:00 UTC.
      {
        'id': 'pay',
        'user_id': 'u_x',
        'type': 'payment',
        'amount': 30,
        'description': 'Order',
        'created_at': '2026-01-01T10:00:00.000+01:00',
      },
      {
        'id': 'top',
        'user_id': 'u_x',
        'type': 'top_up',
        'amount': 20,
        'description': 'Top-up',
        'created_at': '2026-01-01T09:30:00.000Z',
      },
    ]);

    final route = api.routes.firstWhere(
      (r) => r.match('GET', '/wallet/transactions') != null,
    );
    final res = await route.handler(
      const MockRequest(
        method: 'GET',
        path: '/wallet/transactions',
        query: {},
        headers: {'Authorization': 'Bearer tk_u_x_1'},
      ),
    );
    final items = (res.body! as Map)['data'] as List;
    expect([for (final t in items) (t as Map)['id']], ['top', 'pay']);
  });
}

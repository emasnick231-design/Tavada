import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/core/network/mock/mock_accounts.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';

/// Serves `assets/mock/<name>.json` from memory, optionally slowly.
class _SlowBundle extends CachingAssetBundle {
  _SlowBundle(this.assets);

  final Map<String, Object> assets;
  Duration delay = Duration.zero;

  @override
  Future<ByteData> load(String key) async {
    await Future<void>.delayed(delay);
    final name = key.replaceFirst('assets/mock/', '').replaceAll('.json', '');
    final bytes = utf8.encode(jsonEncode(assets[name]));
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    await Future<void>.delayed(delay);
    final name = key.replaceFirst('assets/mock/', '').replaceAll('.json', '');
    return jsonEncode(assets[name]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _SlowBundle bundle;
  late MockDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    bundle = _SlowBundle({
      'account': {
        'wallet': {'balance': 100.0},
      },
      'items': <Object>[],
    });
    db = MockDatabase(
      bundle: bundle,
      prefs: await SharedPreferences.getInstance(),
    );
  });

  test('transactions serialise read-modify-write sequences', () async {
    Future<void> debit(double amount) => db.transaction(() async {
      final doc = await db.document('account');
      final balance = (doc['wallet'] as Map)['balance'] as num;
      // Yield like a real handler does (other I/O) before writing.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await db.saveDocument('account', {
        'wallet': {'balance': balance - amount},
      });
    });

    await Future.wait([debit(30), debit(20), debit(10)]);

    final doc = await db.document('account');
    expect((doc['wallet'] as Map)['balance'], 40);
  });

  test('nested database calls inside a transaction do not deadlock', () async {
    final result = await db
        .transaction(() async {
          await db.insert('items', {'id': 'a'});
          return db.transaction(() => db.collection('items'));
        })
        .timeout(const Duration(seconds: 2));
    expect(result, hasLength(1));
  });

  test('a failing transaction releases the lock', () async {
    await expectLater(
      db.transaction<void>(() async => throw StateError('boom')),
      throwsStateError,
    );
    await db
        .insert('items', {'id': 'b'})
        .timeout(const Duration(seconds: 2));
    expect(await db.collection('items'), hasLength(1));
  });

  test('a slow fixture load never overwrites a newer write', () async {
    bundle.delay = const Duration(milliseconds: 20);
    // Both start loading the cold collection; the insert finishes first.
    final read = db.collection('items');
    await db.insert('items', {'id': 'x'});
    await read;
    expect(await db.collection('items'), hasLength(1));
  });

  test('MockAccounts.modify applies concurrent changes in turn', () async {
    final accounts = MockAccounts(db);
    Future<void> credit(double amount) => accounts.modify('u_x', (doc) async {
      final wallet = doc['wallet'] as Map<String, dynamic>;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return {
        ...doc,
        'wallet': {...wallet, 'balance': (wallet['balance'] as num) + amount},
      };
    });

    // `_fresh` looks the user up in auth_users.
    bundle.assets['auth_users'] = <Object>[];
    await Future.wait([credit(5), credit(7)]);
    final doc = await accounts.load('u_x');
    expect((doc['wallet'] as Map)['balance'], 12);
  });
}

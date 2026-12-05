import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tavada_eats/core/network/mock/mock_database.dart';
import 'package:tavada_eats/core/network/mock/mock_server.dart';
import 'package:tavada_eats/features/auth/data/mock/auth_mock_api.dart';

/// Phone numbers identify exactly one account, and password-reset tokens
/// only work for the email they were issued to (review-1 #1, #6).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockDatabase db;
  late AuthMockApi api;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = MockDatabase(
      bundle: rootBundle,
      prefs: await SharedPreferences.getInstance(),
    );
    api = AuthMockApi(db);
  });

  Future<MockResponse> post(String path, Map<String, dynamic> body) {
    final route = api.routes.firstWhere((r) => r.match('POST', path) != null);
    return Future.value(
      route.handler(
        MockRequest(
          method: 'POST',
          path: path,
          query: const {},
          headers: const {},
          body: body,
        ),
      ),
    );
  }

  String? errorCode(MockResponse res) =>
      ((res.body! as Map)['error'] as Map?)?['code'] as String?;

  Map<String, dynamic> data(MockResponse res) =>
      (res.body! as Map)['data'] as Map<String, dynamic>;

  Future<MockResponse> signUp(String email, String phone) =>
      post('/auth/sign-up', {
        'email': email,
        'phone': phone,
        'password': 'Secret123',
        'code': AuthMockApi.validCode,
        'first_name': 'James',
      });

  test("sign-up rejects another account's phone number", () async {
    // The demo customer's number.
    final res = await signUp('james@mail.com', '+44 7700 900123');
    expect(res.statusCode, 409);
    expect(errorCode(res), 'phone_taken');

    final check = await post('/auth/sign-up/check-phone', {
      'phone': '+447700900123',
    });
    expect(errorCode(check), 'phone_taken');
    final free = await post('/auth/sign-up/check-phone', {
      'phone': '+447700900777',
    });
    expect(free.statusCode, 200);
    expect((await signUp('james@mail.com', '+447700900777')).statusCode, 201);
  });

  test('phone login refuses a number shared by two accounts', () async {
    // Legacy data from before the uniqueness check.
    await db.insert('auth_users', {
      'id': 'u_dupe',
      'first_name': 'James',
      'email': 'james@mail.com',
      'phone': '+447700900123',
      'password': 'Secret123',
    });
    final res = await post('/auth/login/phone/verify', {
      'phone': '+447700900123',
      'code': AuthMockApi.validCode,
    });
    expect(res.statusCode, 404);
  });

  test('a reset token only resets its own email, once', () async {
    const email = 'emasnick231@gmail.com';
    final verified = await post('/auth/otp/verify', {
      'destination': email,
      'code': AuthMockApi.validCode,
      'purpose': 'reset_password',
    });
    final token = data(verified)['verification_token'] as String;

    final other = await post('/auth/password/reset', {
      'email': 'tunde@tavadaeats.com',
      'verification_token': token,
      'password': 'Hijacked9!',
    });
    expect(errorCode(other), 'invalid_token');

    final ok = await post('/auth/password/reset', {
      'email': email,
      'verification_token': token,
      'password': 'Brandnew9!',
    });
    expect(ok.statusCode, 200);

    final reused = await post('/auth/password/reset', {
      'email': email,
      'verification_token': token,
      'password': 'Again999!',
    });
    expect(errorCode(reused), 'invalid_token');

    final forged = await post('/auth/password/reset', {
      'email': email,
      'verification_token': 'vt_123',
      'password': 'Forged99!',
    });
    expect(errorCode(forged), 'invalid_token');
  });
}

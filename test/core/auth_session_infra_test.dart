import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/models/user_profile.dart';
import 'package:tavada_eats/core/network/interceptors/auth_interceptor.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/core/storage/secure_storage.dart';

import '../helpers/helpers.dart';

class _MockSecureStorage extends Mock implements FlutterSecureStorage {}

const _user = UserProfile(
  id: 'u1',
  firstName: 'Abraham',
  lastName: 'Emas',
  email: 'abraham@mail.com',
);

void main() {
  late _MockSecureStorage keychain;
  late SecureStorage storage;

  setUp(() {
    keychain = _MockSecureStorage();
    storage = SecureStorage(keychain);
    when(
      () => keychain.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => keychain.delete(key: any(named: 'key')),
    ).thenAnswer((_) async {});
  });

  group('SecureStorage', () {
    test('a failed read is retried instead of cached as "no token"', () async {
      var calls = 0;
      when(() => keychain.read(key: any(named: 'key'))).thenAnswer((_) async {
        if (calls++ == 0) throw PlatformExceptionLike();
        return 'tk_u1_1';
      });
      expect(await storage.readAccessToken(), isNull);
      expect(await storage.readAccessToken(), 'tk_u1_1');
    });

    test('a session without refresh token drops the previous one', () async {
      await storage.writeTokens(accessToken: 'tk_u2_1');
      verify(() => keychain.delete(key: 'auth.refresh_token')).called(1);
    });

    test('clear never throws', () async {
      when(
        () => keychain.delete(key: any(named: 'key')),
      ).thenThrow(PlatformExceptionLike());
      await storage.clear();
      expect(await storage.readAccessToken(), isNull);
    });
  });

  group('SessionCubit', () {
    setUp(buildTestHydratedStorage);

    test('signs out even when the keychain fails', () async {
      final cubit = SessionCubit(storage);
      await cubit.signIn(user: _user, accessToken: 'tk_u1_1');
      when(
        () => keychain.delete(key: any(named: 'key')),
      ).thenThrow(PlatformExceptionLike());
      await cubit.signOut();
      expect(cubit.state.isGuest, isTrue);
      await cubit.close();
    });

    test('a guest session forgets tokens left by a previous install', () async {
      final cubit = SessionCubit(storage);
      await cubit.reconcileCredentials();
      verify(() => keychain.delete(key: 'auth.access_token')).called(1);
      await cubit.close();
    });
  });

  group('AuthInterceptor', () {
    late bool signedIn;
    late int signOuts;
    late Dio dio;

    setUp(() {
      signedIn = true;
      signOuts = 0;
      when(
        () => keychain.read(key: any(named: 'key')),
      ).thenAnswer((_) async => 'tk_u1_1');
      final interceptor = AuthInterceptor(
        storage,
        localeProvider: () => 'en',
        isAuthenticated: () => signedIn,
        onUnauthorized: () async {
          signOuts++;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          signedIn = false;
        },
      );
      dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
        ..interceptors.addAll([
          interceptor,
          InterceptorsWrapper(
            onRequest: (options, handler) async {
              if (options.path == '/switch') {
                await storage.writeTokens(accessToken: 'tk_u2_1');
              }
              final auth = options.headers['Authorization'];
              final status = options.path == '/ok' ? 200 : 401;
              final response = Response<Object?>(
                requestOptions: options,
                statusCode: status,
                data: {'auth': auth},
              );
              if (status == 200) {
                handler.resolve(response);
              } else {
                handler.reject(
                  DioException.badResponse(
                    statusCode: status,
                    requestOptions: options,
                    response: response,
                  ),
                  true,
                );
              }
            },
          ),
        ]);
    });

    test('guests never send a stored token', () async {
      signedIn = false;
      final res = await dio.get<Map<String, dynamic>>('/ok');
      expect(res.data!['auth'], isNull);
    });

    test('signed-in requests carry the token', () async {
      final res = await dio.get<Map<String, dynamic>>('/ok');
      expect(res.data!['auth'], 'Bearer tk_u1_1');
    });

    test('parallel 401s sign out exactly once', () async {
      await Future.wait([
        for (var i = 0; i < 3; i++)
          dio.get<Object?>('/wallet').then((_) {}, onError: (_) {}),
      ]);
      expect(signOuts, 1);
      expect(signedIn, isFalse);
    });

    test('a 401 from the auth endpoints is not a session problem', () async {
      await dio.post<Object?>('/auth/login').then((_) {}, onError: (_) {});
      expect(signOuts, 0);
    });

    test('a 401 for an older token does not sign out the new user', () async {
      // Another account signs in while this request is in flight.
      await dio.get<Object?>('/switch').then((_) {}, onError: (_) {});
      expect(signOuts, 0);
    });
  });
}

class PlatformExceptionLike implements Exception {}

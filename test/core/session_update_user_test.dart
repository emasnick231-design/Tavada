import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/models/user_profile.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/core/storage/secure_storage.dart';

import '../helpers/helpers.dart';

class _MockSecureStorage extends Mock implements SecureStorage {}

const _tunde = UserProfile(
  id: 'u_tunde',
  firstName: 'Tunde',
  lastName: 'Bakare',
  email: 't@x.com',
);

void main() {
  late _MockSecureStorage secure;

  setUp(() {
    buildTestHydratedStorage();
    secure = _MockSecureStorage();
    when(
      () => secure.writeTokens(
        accessToken: any(named: 'accessToken'),
        refreshToken: any(named: 'refreshToken'),
      ),
    ).thenAnswer((_) async {});
    when(secure.clear).thenAnswer((_) async {});
  });

  test('updates the signed-in customer', () async {
    final cubit = SessionCubit(secure);
    await cubit.signIn(user: _tunde, accessToken: 'tk');
    cubit.updateUser(_tunde.copyWith(avatarUrl: '/me.png'));
    expect(cubit.state.user?.avatarUrl, '/me.png');
    await cubit.close();
  });

  test(
    'a late profile answer after sign-out never signs them back in',
    () async {
      final cubit = SessionCubit(secure);
      await cubit.signIn(user: _tunde, accessToken: 'tk');
      await cubit.signOut();
      cubit.updateUser(_tunde.copyWith(avatarUrl: '/me.png'));
      expect(cubit.state.isGuest, isTrue);
      await cubit.close();
    },
  );

  test("never writes one account's profile over another's", () async {
    final cubit = SessionCubit(secure);
    const ada = UserProfile(
      id: 'u_ada',
      firstName: 'Ada',
      lastName: 'Obi',
      email: 'a@x.com',
    );
    await cubit.signIn(user: ada, accessToken: 'tk');
    cubit.updateUser(_tunde);
    expect(cubit.state.user, ada);
    await cubit.close();
  });
}

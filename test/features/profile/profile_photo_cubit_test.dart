import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/core/models/user_profile.dart';
import 'package:tavada_eats/features/profile/domain/repositories/account_settings_repository.dart';
import 'package:tavada_eats/features/profile/presentation/bloc/profile_photo_cubit.dart';

class _Settings extends Mock implements AccountSettingsRepository {}

void main() {
  const user = UserProfile(
    id: 'u_tunde',
    firstName: 'Tunde',
    lastName: 'Bakare',
    email: 't@x.com',
    avatarUrl: '/data/mock_media/avatar.png',
  );
  late _Settings settings;

  setUpAll(() => registerFallbackValue(Uint8List(0)));
  setUp(() => settings = _Settings());

  test('a failed upload keeps the framing open for a retry', () async {
    when(
      () => settings.updateAvatar(any()),
    ).thenAnswer((_) async => const Left(NetworkFailure()));
    final saved = <UserProfile>[];
    final cubit = ProfilePhotoCubit(settings, onSaved: saved.add)
      ..picked('/tmp/me.jpg');
    await cubit.upload(Uint8List(4));
    expect(cubit.state.status.isFailure, isTrue);
    expect(cubit.state.pickedPath, '/tmp/me.jpg');
    expect(saved, isEmpty);
    await cubit.close();
  });

  test('the session still gets the photo when the screen closed while it '
      'was saving', () async {
    final answer = Completer<Either<Failure, UserProfile>>();
    when(() => settings.updateAvatar(any())).thenAnswer((_) => answer.future);
    final saved = <UserProfile>[];
    final cubit = ProfilePhotoCubit(settings, onSaved: saved.add)
      ..picked('/tmp/me.jpg');
    final upload = cubit.upload(Uint8List(4));
    await cubit.close();
    answer.complete(const Right(user));
    await upload;
    expect(saved, [user]);
  });

  test('picking or backing out is ignored while a save runs', () async {
    final answer = Completer<Either<Failure, UserProfile>>();
    when(() => settings.updateAvatar(any())).thenAnswer((_) => answer.future);
    final cubit = ProfilePhotoCubit(settings)..picked('/tmp/me.jpg');
    final upload = cubit.upload(Uint8List(4));
    cubit
      ..cancelFraming()
      ..picked('/tmp/other.jpg');
    expect(cubit.state.status.isSubmitting, isTrue);
    expect(cubit.state.pickedPath, '/tmp/me.jpg');
    // A second tap on "Use this photo" doesn't upload twice.
    await cubit.upload(Uint8List(4));
    verify(() => settings.updateAvatar(any())).called(1);

    answer.complete(const Right(user));
    await upload;
    expect(cubit.state.status.isSuccess, isTrue);
    expect(cubit.state.change, PhotoChange.updated);
    await cubit.close();
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/error/result.dart';
import 'package:tavada_eats/features/auth/domain/repositories/auth_repository.dart';
import 'package:tavada_eats/features/auth/presentation/bloc/reset_password_cubit.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

/// Typing while a submit is running must not re-enable the button and
/// send the request twice (review-1 #8).
void main() {
  test('edits during a reset submit are ignored, no double submit', () async {
    final repository = _MockAuthRepository();
    final pending = Completer<Result<Unit>>();
    when(
      () => repository.resetPassword(
        email: any(named: 'email'),
        resetToken: any(named: 'resetToken'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) => pending.future);
    final cubit = ResetPasswordCubit(repository)
      ..passwordChanged('Brandnew9!')
      ..confirmationChanged('Brandnew9!');

    unawaited(cubit.submit(email: 'a@b.c', resetToken: 'vt_1'));
    cubit.confirmationChanged('Brandnew9!x');
    expect(cubit.state.status.isSubmitting, isTrue);
    expect(cubit.state.confirmation, 'Brandnew9!');
    await cubit.submit(email: 'a@b.c', resetToken: 'vt_1');

    pending.complete(const Right(unit));
    await Future<void>.delayed(Duration.zero);
    verify(
      () => repository.resetPassword(
        email: any(named: 'email'),
        resetToken: any(named: 'resetToken'),
        password: any(named: 'password'),
      ),
    ).called(1);
    expect(cubit.state.status.isSuccess, isTrue);
    await cubit.close();
  });
}

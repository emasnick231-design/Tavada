import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/core/error/failure.dart';
import 'package:tavada_eats/core/error/result.dart';
import 'package:tavada_eats/features/profile/domain/repositories/account_settings_repository.dart';
import 'package:tavada_eats/features/profile/presentation/bloc/update_phone_bloc.dart';

class _MockSettingsRepository extends Mock
    implements AccountSettingsRepository {}

/// "Change number" returns to the number the code was sent to, which the
/// page now shows (review-5 #4); resends are only confirmed once they
/// succeeded (review-5 #11).
void main() {
  test('editing the number keeps the one the code went to', () async {
    final repository = _MockSettingsRepository();
    when(
      () => repository.requestPhoneCode(any()),
    ).thenAnswer((_) async => const Right(30));
    final bloc = UpdatePhoneBloc(repository, initialPhone: '+447700900123')
      ..add(const UpdatePhoneChanged(e164: '+2348031112222', isValid: true))
      ..add(const UpdatePhoneSubmitted());
    await bloc.stream.firstWhere((s) => s.awaitingCode);
    expect(bloc.state.codesSent, 1);

    bloc.add(const UpdatePhoneEditNumber());
    await bloc.stream.firstWhere((s) => !s.awaitingCode);
    expect(bloc.state.phone, '+2348031112222');
    await bloc.close();
  });

  test('a failed resend is not counted as sent', () async {
    final repository = _MockSettingsRepository();
    when(
      () => repository.requestPhoneCode(any()),
    ).thenAnswer((_) async => const Right(30));
    final bloc = UpdatePhoneBloc(repository, initialPhone: '+447700900123')
      ..add(const UpdatePhoneChanged(e164: '+447700900555', isValid: true))
      ..add(const UpdatePhoneSubmitted());
    await bloc.stream.firstWhere((s) => s.awaitingCode);

    when(
      () => repository.requestPhoneCode(any()),
    ).thenAnswer((_) async => const Left(NetworkFailure()));
    bloc.add(const UpdatePhoneSubmitted());
    await bloc.stream.firstWhere((s) => s.failure != null);
    expect(bloc.state.codesSent, 1);
    await bloc.close();
  });
}

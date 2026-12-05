import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tavada_eats/app/router/app_routes.dart';
import 'package:tavada_eats/core/di/injection.dart';
import 'package:tavada_eats/core/l10n/l10n.dart';
import 'package:tavada_eats/features/auth/domain/repositories/auth_repository.dart';
import 'package:tavada_eats/features/auth/presentation/flow/auth_flow.dart';
import 'package:tavada_eats/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:tavada_eats/shared/widgets/widgets.dart';

/// Sign up · step 2 — phone number. Local form state; the number is only
/// checked for availability here (one account per number, so phone login
/// is unambiguous) and saved once the email code is verified.
class SignUpPhonePage extends StatefulWidget {
  const SignUpPhonePage({required this.args, super.key});

  final AuthFlowArgs args;

  @override
  State<SignUpPhonePage> createState() => _SignUpPhonePageState();
}

class _SignUpPhonePageState extends State<SignUpPhonePage> {
  PhoneNumber? _phone;
  bool _checking = false;
  String? _error;

  Future<void> _continue() async {
    final phone = _phone;
    if (phone == null || !phone.isValid || _checking) return;
    final l10n = context.l10n;
    setState(() {
      _checking = true;
      _error = null;
    });
    final result = await sl<AuthRepository>().checkPhoneAvailable(phone.e164);
    if (!mounted) return;
    setState(() => _checking = false);
    // Ignore a stale answer if the number was edited meanwhile.
    if (_phone?.e164 != phone.e164) return;
    final failure = result.fold((f) => f, (_) => null);
    if (failure != null) {
      setState(() => _error = authErrorMessage(failure, l10n));
      return;
    }
    final args = widget.args;
    unawaited(
      context.push(
        AppRoutes.signUpPassword,
        extra: args.copyWith(
          draft: args.draft.copyWith(phone: phone.e164),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final initial = widget.args.draft.phone;
    final initialCountry = Country.fromE164(initial) ?? Country.gb;
    return AuthScaffold(
      title: l10n.authPhoneTitle,
      subtitle: l10n.authPhoneSubtitle,
      children: [
        PhoneNumberField(
          autofocus: true,
          initialCountry: initialCountry,
          initialNumber: initial.isEmpty
              ? null
              : initial.replaceFirst('+${initialCountry.dialCode}', ''),
          countryPickerTitle: l10n.authSelectCountry,
          searchHint: l10n.authSearchCountry,
          errorText: _error,
          onChanged: (value) => setState(() {
            _phone = value;
            _error = null;
          }),
          onSubmitted: (_) => unawaited(_continue()),
        ),
        const SizedBox(height: 24),
        AppButton(
          label: l10n.commonContinue,
          isLoading: _checking,
          onPressed: (_phone?.isValid ?? false) ? _continue : null,
        ),
      ],
    );
  }
}

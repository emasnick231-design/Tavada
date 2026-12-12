import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tavada_eats/app/flavor/flavor_config.dart';
import 'package:tavada_eats/app/router/app_router.dart';
import 'package:tavada_eats/core/di/injection.dart';
import 'package:tavada_eats/core/l10n/l10n.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/core/storage/secure_storage.dart';
import 'package:tavada_eats/core/theme/theme.dart';
import 'package:tavada_eats/features/onboarding/presentation/pages/splash_page.dart';

import '../../helpers/helpers.dart';

class _MockAppRouter extends Mock implements AppRouter {}

void main() {
  setUp(() {
    buildTestHydratedStorage();
    final router = _MockAppRouter();
    when(() => router.launchDestination).thenReturn('/next');
    sl
      ..registerSingleton<FlavorConfig>(FlavorConfig.prod())
      ..registerSingleton<AppRouter>(router);
  });

  tearDown(sl.reset);

  Future<void> pumpSplash(WidgetTester tester, {bool reduceMotion = false}) {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SplashPage()),
        GoRoute(path: '/next', builder: (_, _) => const Text('next screen')),
      ],
    );
    return tester.pumpWidget(
      BlocProvider(
        create: (_) =>
            SessionCubit(SecureStorage(const FlutterSecureStorage())),
        child: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: MaterialApp.router(
            theme: AppTheme.light,
            supportedLocales: supportedAppLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            routerConfig: router,
          ),
        ),
      ),
    );
  }

  testWidgets('plays the whole sequence, then opens the app', (tester) async {
    await pumpSplash(tester);
    for (var ms = 0; ms < 2600; ms += 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.bySemanticsLabel('TAVADA EATS'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('next screen'), findsOneWidget);
  });

  testWidgets('reduced motion: short calm version, then the app', (
    tester,
  ) async {
    await pumpSplash(tester, reduceMotion: true);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('TAVADA EATS'), findsOneWidget);

    await tester.pump(SplashPage.reducedDuration);
    await tester.pumpAndSettle();
    expect(find.text('next screen'), findsOneWidget);
  });
}

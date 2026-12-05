import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tavada_eats/app/app.dart';
import 'package:tavada_eats/app/flavor/flavor_config.dart';
import 'package:tavada_eats/core/bloc/app_bloc_observer.dart';
import 'package:tavada_eats/core/di/injection.dart';
import 'package:tavada_eats/core/l10n/l10n.dart';
import 'package:tavada_eats/core/logging/app_logger.dart';
import 'package:tavada_eats/core/theme/theme.dart';

/// Shared start-up for every flavor entry point.
Future<void> bootstrap(FlavorConfig config) async {
  await runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      AppLogger.configure(enabled: !config.isProd);

      FlutterError.onError = (details) {
        AppLogger.instance.error(
          'Flutter error',
          details.exception,
          details.stack,
        );
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        AppLogger.instance.error('Platform error', error, stack);
        return true;
      };

      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      Intl.defaultLocale = 'en_GB';

      await _start(config);
    },
    (error, stack) =>
        AppLogger.instance.error('Uncaught zone error', error, stack),
  );
}

/// Storage, DI and the app. A failure here (corrupt prefs, storage
/// unavailable, …) shows a retry screen instead of leaving the user on the
/// native splash forever.
Future<void> _start(FlavorConfig config) async {
  try {
    HydratedBloc.storage = await HydratedStorage.build(
      storageDirectory: kIsWeb
          ? HydratedStorageDirectory.web
          : HydratedStorageDirectory(
              (await getApplicationSupportDirectory()).path,
            ),
    );
    Bloc.observer = AppBlocObserver(verbose: config.isDev);

    await configureDependencies(config);
  } on Object catch (error, stack) {
    AppLogger.instance.error('App start-up failed', error, stack);
    runApp(
      _StartupFailureApp(
        onRetry: () async {
          await sl.reset();
          await _start(config);
        },
      ),
    );
    return;
  }

  runApp(TavadaApp(config: config));
}

/// Minimal, dependency-free screen shown when start-up fails.
class _StartupFailureApp extends StatefulWidget {
  const _StartupFailureApp({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  State<_StartupFailureApp> createState() => _StartupFailureAppState();
}

class _StartupFailureAppState extends State<_StartupFailureApp> {
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    await widget.onRetry();
    if (mounted) setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      supportedLocales: supportedAppLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: Builder(
        builder: (context) {
          final l10n = context.l10n;
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.errorTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(l10n.errorUnexpected, textAlign: TextAlign.center),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _retrying ? null : _retry,
                        child: Text(l10n.commonRetry),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

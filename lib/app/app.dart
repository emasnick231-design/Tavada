import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:tavada_eats/app/flavor/flavor_config.dart';
import 'package:tavada_eats/app/router/app_router.dart';
import 'package:tavada_eats/core/di/injection.dart';
import 'package:tavada_eats/core/l10n/l10n.dart';
import 'package:tavada_eats/core/network/cache/response_cache.dart';
import 'package:tavada_eats/core/session/session_cubit.dart';
import 'package:tavada_eats/core/session/user_data_vault.dart';
import 'package:tavada_eats/core/settings/settings_cubit.dart';
import 'package:tavada_eats/core/storage/local_storage.dart';
import 'package:tavada_eats/core/theme/theme.dart';
import 'package:tavada_eats/core/utils/haptics.dart';
import 'package:tavada_eats/features/auth/presentation/flow/auth_flow.dart';
import 'package:tavada_eats/features/cart/presentation/bloc/cart_bloc.dart';
import 'package:tavada_eats/features/profile/presentation/bloc/account_bloc.dart';
import 'package:tavada_eats/features/search/presentation/bloc/search_cubit.dart';
import 'package:tavada_eats/shared/widgets/feedback/offline_banner.dart';

/// Root widget: app-scoped blocs, theme, localization and router.
class TavadaApp extends StatelessWidget {
  const TavadaApp({required this.config, super.key});

  final FlavorConfig config;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<SessionCubit>.value(value: sl<SessionCubit>()),
        BlocProvider<SettingsCubit>.value(value: sl<SettingsCubit>()),
        BlocProvider<CartBloc>.value(value: sl<CartBloc>()),
      ],
      child: BlocListener<SessionCubit, SessionState>(
        // User-scoped state must not leak to the next person on the device.
        listenWhen: (a, b) {
          if (a.user?.id == b.user?.id) return false;
          _previousUserId = a.user?.id;
          return true;
        },
        listener: _onUserChanged,
        child: BlocConsumer<SettingsCubit, SettingsState>(
          listenWhen: (a, b) => a.hapticsEnabled != b.hapticsEnabled,
          listener: (_, state) => Haptics.enabled = state.hapticsEnabled,
          builder: (context, settings) {
            Haptics.enabled = settings.hapticsEnabled;
            return MaterialApp.router(
              title: config.appName,
              debugShowCheckedModeBanner: config.showDebugBanner,
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              themeMode: settings.themeMode,
              locale: settings.locale,
              supportedLocales: supportedAppLocales,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              routerConfig: sl<AppRouter>().router,
              builder: (context, child) => _ThemeSync(
                child: OfflineBanner(
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  static String? _previousUserId;

  /// Signing out (or switching account) removes everything about the
  /// previous customer from the app: basket, cached wallet, recent searches
  /// (and, in [SessionCubit], the delivery address). Their basket and
  /// searches are put away in the [UserDataVault] and come back when they
  /// sign in again; a guest who signs in keeps theirs too. Half-finished
  /// auth flows never carry over.
  static void _onUserChanged(BuildContext context, SessionState session) {
    sl<AccountBloc>().add(const AccountReset());
    AuthFlowMemory.clear();
    // Cache keys are per user already; this also frees the space and drops
    // anything still in flight for the previous account.
    unawaited(sl<ResponseCache>().clear());
    final vault = sl<UserDataVault>();
    final storage = sl<LocalStorage>();
    final cart = context.read<CartBloc>();
    var recent = storage.getStringList(StorageKeys.recentSearches);

    final previous = _previousUserId;
    if (previous != null) {
      unawaited(vault.saveBasket(previous, cart.state.toJson()));
      unawaited(vault.saveRecentSearches(previous, recent));
      cart.add(const CartCleared());
      recent = const [];
    }

    final next = session.user?.id;
    if (next != null) {
      final basket = vault.basket(next);
      if (basket != null) cart.add(CartRestored(basket));
      recent = {...recent, ...vault.recentSearches(next)}.take(8).toList();
    }

    unawaited(
      recent.isEmpty
          ? SearchCubit.clearStoredRecent(storage)
          : storage.setStringList(StorageKeys.recentSearches, recent),
    );
  }
}

/// Keeps everything that is not read from the [Theme] in step with light /
/// dark mode: text styles ([AppTypography.brightness]), skeleton shimmer and
/// the status / navigation bar icons. When the mode changes, every screen
/// (including ones kept alive in the background) is rebuilt in place, so
/// nothing is left in the old colours and no state is lost.
class _ThemeSync extends StatefulWidget {
  const _ThemeSync({required this.child});

  final Widget child;

  @override
  State<_ThemeSync> createState() => _ThemeSyncState();
}

class _ThemeSyncState extends State<_ThemeSync> {
  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    if (AppTypography.brightness != brightness) {
      AppTypography.brightness = brightness;
      WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll());
    }
    final dark = brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
          ),
      child: SkeletonizerConfig(
        data: AppTheme.skeletonFor(brightness),
        child: widget.child,
      ),
    );
  }

  void _rebuildAll() {
    if (!mounted) return;
    void mark(Element element) {
      element
        ..markNeedsBuild()
        ..visitChildren(mark);
    }

    (context as Element).visitChildren(mark);
  }
}

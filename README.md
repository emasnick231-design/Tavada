# Tavada Eats

[![CI](https://github.com/emasnick231-design/Tavada/actions/workflows/ci.yml/badge.svg?branch=develop)](https://github.com/emasnick231-design/Tavada/actions/workflows/ci.yml)

Food delivery app for African restaurants, built with Flutter (Android + iOS).

This is a personal project. There's no real backend behind it yet, so the app
ships with a mock API (more on that below). That means you can install the APK
and go through every flow: browse, order, pay, track.

<p>
  <img src="docs/screenshots/01-splash.png" width="230" alt="Splash screen">
  <img src="docs/screenshots/02-home.png" width="230" alt="Home feed">
</p>

## Download

Android: [latest release](https://github.com/emasnick231-design/Tavada/releases/latest).
There's no iOS build to download yet.

To log in, either sign up with any email or use `emasnick231@gmail.com` /
`Password1!`. The OTP is always `1234`.

## Stack

- Flutter 3.44, Dart 3.12
- flutter_bloc + freezed, bloc_concurrency
- go_router
- get_it
- dio, with [dio_policy_cache](https://pub.dev/packages/dio_policy_cache) for HTTP caching
- fpdart
- hydrated_bloc (session, settings, basket)
- flutter_map
- bloc_test, mocktail, very_good_analysis

## Running it

```bash
flutter pub get
./tool/codegen.sh
flutter run --flavor dev -t lib/main_dev.dart
```

There are three flavors: `dev`, `staging` and `prod`, each with its own entry
point in `lib/`. Staging adds extra latency and fails about 8% of requests on
purpose, which is useful for checking error and retry states.

`--dart-define=SKIP_ONBOARDING=true` skips onboarding and drops you on the home
screen.

```bash
flutter analyze
flutter test
```

## Structure

It's organised by feature. Each feature registers its own dependencies and
routes, so adding one doesn't mean editing a central router or DI file.

```
lib/
├── main_dev.dart / main_staging.dart / main_prod.dart
├── app/
│   ├── bootstrap.dart            # error zone, logging, storage, DI, runApp
│   ├── app.dart                  # MaterialApp.router, theme, locale, app-wide blocs
│   ├── flavor/flavor_config.dart
│   ├── router/
│   │   ├── app_router.dart       # GoRouter + redirects (welcome → location → home)
│   │   ├── app_routes.dart       # every path in one place
│   │   ├── deep_links.dart       # tavada:// and https links → app routes
│   │   └── app_transitions.dart
│   └── view/app_shell.dart       # bottom nav + tab switching
├── core/
│   ├── bloc/                     # BlocObserver, event transformers, ViewStatus
│   ├── di/injection.dart         # get_it setup, calls each feature module
│   ├── error/                    # AppException → Failure, Result type, guard()
│   ├── extensions/
│   ├── l10n/                     # shared strings + merged/generated localizations
│   ├── logging/
│   ├── models/                   # Money, GeoPoint, DeliveryAddress, UserProfile
│   ├── network/
│   │   ├── api_client.dart       # thin wrapper over Dio
│   │   ├── dio_factory.dart
│   │   ├── interceptors/         # auth headers, locale, delivery location
│   │   └── mock/                 # mock server, routes, persisted fixture DB
│   ├── session/                  # SessionCubit (user, address)
│   ├── settings/                 # SettingsCubit (language, haptics)
│   ├── storage/                  # shared_preferences + secure storage wrappers
│   ├── theme/                    # tokens, colour scheme, typography, ThemeData
│   └── utils/                    # formatters, validators, haptics
├── shared/widgets/
│   ├── animations/  buttons/  display/  feedback/  inputs/
│   ├── layout/  map/  media/  sheets/
│   └── widgets.dart              # barrel file
└── features/                     # see below
```

Every feature follows the same layout. `orders` as an example:

```
features/orders/
├── data/
│   ├── datasources/orders_remote_data_source.dart
│   ├── repositories/orders_repository_impl.dart
│   └── mock/orders_mock_api.dart        # fake endpoints for demo builds
├── domain/
│   ├── entities/order.dart              # freezed + json_serializable
│   └── repositories/orders_repository.dart
├── presentation/
│   ├── bloc/order_cubit.dart
│   ├── pages/order_tracking_page.dart
│   ├── pages/order_timeline_page.dart
│   └── widgets/order_widgets.dart
├── l10n/orders_en.arb, orders_tr.arb
├── orders_module.dart                   # get_it registrations + mock routes
└── orders_routes.dart                   # GoRoutes for this feature
```

Features that only combine data from others (home, search, stores, basket)
have just a `presentation/` layer.

| Feature | What it covers |
|---|---|
| `onboarding` | splash, welcome screen |
| `auth` | sign up, log in (email or phone), OTP, forgot / reset password |
| `location` | location permission, map picker, address search |
| `catalog` | restaurants, menus, categories, reviews (shared by other features) |
| `home` | home feed, filters, "see all" lists |
| `stores` | stores tab |
| `search` | search with suggestions and recent searches |
| `restaurant` | restaurant page, menu search, dish options, reviews |
| `cart` | basket state, persisted across restarts |
| `basket` | basket tab, ongoing and past orders |
| `checkout` | delivery / pickup, payment method, gift, instructions, quote |
| `orders` | placing orders, live tracking, timeline, rating |
| `profile` | wallet, rewards, account settings, notifications, language |
| `support` | help articles, support chat |

A request goes through the same layers in every feature:

```mermaid
flowchart LR
  Page --> Bloc[Bloc / Cubit] --> Repo[Repository]
  Repo --> DS[Remote data source] --> Api[ApiClient]
  Api --> Auth[Auth interceptor] --> Cache[Cache interceptor] --> Log[Logger]
  Log --> Server{Real API or<br/>mock interceptor}
```

The auth interceptor adds the token, language and delivery location. The
cache sits after it because all three are part of the cache key.

Tests mirror the same structure under `test/` (`core/`, `features/<name>/`).

## Deep links

The app opens these links and maps each one onto an existing route:

| Link | Opens | Needs an account |
|---|---|---|
| `tavada://restaurant/<id>` | restaurant page, `/restaurant/<id>` | no |
| `tavada://order/<id>` | order tracking, `/orders/<id>` | yes |
| `tavada://search?q=<text>` | search results, `/search?q=<text>` | no |

`https://tavada.app/restaurant/<id>`, `/order/<id>` and `/search?q=<text>`
work the same way. The share button on a restaurant page shares the https
link. Mapping and validation live in `lib/app/router/deep_links.dart`.

- Each flavour has its own scheme (`tavada`, `tavada-stg`, `tavada-dev`) so
  all three can be installed side by side.
- The https links aren't verified App Links / Universal Links since we don't
  own `tavada.app`. On Android 12+ they open in the browser unless "Open
  supported links" is on; on iOS they open in Safari.
- Order links need an account: signed-out users log in first, then land on
  the order. Anything that doesn't match shows the not-found page.

To try them on the dev flavour: `mide-lagos` is in the mock restaurants, and
order `17948063` belongs to the demo account above.

```bash
# Android
adb shell am start -a android.intent.action.VIEW -d "tavada-dev://restaurant/mide-lagos"
adb shell am start -a android.intent.action.VIEW -d "tavada-dev://order/17948063"
adb shell am start -a android.intent.action.VIEW -d "tavada-dev://search?q=jollof"
adb shell am start -a android.intent.action.VIEW -p com.tavadaeats.app.dev \
  -d "https://tavada.app/restaurant/mide-lagos"

# iOS simulator
xcrun simctl openurl booted "tavada-dev://restaurant/mide-lagos"
xcrun simctl openurl booted "tavada-dev://order/17948063"
```

For staging or prod, use `tavada-stg://` or `tavada://`, e.g.
`adb shell am start -a android.intent.action.VIEW -d "tavada://restaurant/mide-lagos"`.

## Testing

191 tests across unit, bloc, widget and integration tests (bloc_test and
mocktail). They run on GitHub Actions on every push to `develop`, together with
a format check and `flutter analyze`.

What they cover:

- Repositories against the real mock API, so a fixture that doesn't match its
  entity fails in a test instead of at runtime.
- Blocs, the session and the network layer, including the awkward cases:
  double submits, a slow response arriving after a newer one, and sign-out
  while requests are still in flight.
- Deep links: parsing every link shape, and the redirect from a signed-out link
  through login to the right page.
- The HTTP cache wired the way the app uses it: cache hits, reading back from
  disk after a restart, offline fallback, and clearing on sign-out.

## Notes

A few decisions that aren't obvious from the folder structure:

- The mock API is a Dio interceptor, not fake repositories. Requests go through
  the real `ApiClient` and the interceptor answers them from JSON fixtures in
  `assets/mock`. Repositories and JSON parsing are the same code that would run
  against a real server, and switching over is `--dart-define=USE_MOCK_API=false`
  plus `API_BASE_URL`.
- Repositories return `Either<Failure, T>` instead of throwing, so the UI has
  to deal with the failure case.
- Prices are stored in minor units (pence), not doubles.
- GET responses are cached with
  [dio_policy_cache](https://pub.dev/packages/dio_policy_cache), a package I
  pulled out of this app. Each endpoint picks how long its data stays fresh
  (reference data 12 h, catalog 5 min, search 45 s), the last copy is shown
  when offline, and everything is cleared on sign-out.
- The home feed and reviews keep a request counter, so a slow response that
  comes back after a newer one is ignored instead of overwriting it.
- Checkout uses `droppable()` on submit, so a double tap can't place two
  orders. Search is debounced and drops responses from older queries.
- Strings live next to each feature (`features/*/l10n`) and get merged into the
  app ARB files by `tool/l10n_merge.dart`. English and Turkish for now.

## Not done yet

- Real backend
- Google / Apple sign-in (the buttons are there but only show "coming soon")
- Push notifications
- Order cancellation
- Saved addresses
- iOS release build

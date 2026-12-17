# Tavada Eats

[![CI](https://github.com/emasnick231-design/Tavada/actions/workflows/ci.yml/badge.svg?branch=develop)](https://github.com/emasnick231-design/Tavada/actions/workflows/ci.yml)

A food delivery app for African restaurants, built with Flutter.

I built this on my own to have one app where I could do things properly from
start to finish: the architecture, the tests, the release setup, all of it.
There's no real backend yet, so the app comes with a mock API built in. You can
install it and go through everything: browse restaurants, order, pay and track
the delivery.

<p>
  <img src="docs/screenshots/01-splash.png" width="230" alt="Splash screen">
  <img src="docs/screenshots/02-home.png" width="230" alt="Home feed">
</p>

## Try it

Grab the APK from the [latest release](https://github.com/emasnick231-design/Tavada/releases/latest).
There's no iOS build to download yet.

You can sign up with any email, or log in with `emasnick231@gmail.com` /
`Password1!`. The OTP code is always `1234`.

## Running it locally

```bash
flutter pub get
./tool/codegen.sh
flutter run --flavor dev -t lib/main_dev.dart
```

There are three flavours, `dev`, `staging` and `prod`. Staging is the fun one:
it slows requests down and fails about 8% of them on purpose, so I could see
every error and retry screen before anyone else did. If you want to skip
onboarding, add `--dart-define=SKIP_ONBOARDING=true`.

## How it's put together

The code is split by feature (auth, home, restaurant, checkout, orders, profile
and so on, 14 in total). Each feature has its own folder with its data, domain
and UI code, and it registers its own routes and dependencies. That way adding
or changing a feature doesn't mean touching one giant router or DI file.

When a screen needs data, its bloc asks a repository, the repository calls a
data source, and the data source goes through one `ApiClient` built on Dio.
Every request then passes through the same steps in order: the auth
interceptor adds the token, the language and the delivery location; the cache
checks whether it already has a fresh copy; the logger prints it in debug
builds; and finally it reaches either the real API or, in demo builds, the mock
API.

The cache comes after auth on purpose. The token, language and location are
part of the cache key, so two users, or the same user at two addresses, never
see each other's cached data.

The main pieces are flutter_bloc with freezed, go_router, get_it, dio and
fpdart. State that should survive a restart (session, settings, basket) uses
hydrated_bloc.

## Some decisions worth explaining

**The mock API sits inside Dio.** I didn't fake the repositories. Requests go
through the real `ApiClient`, and an interceptor answers them from JSON files in
`assets/mock`. So the parsing and repository code is the same code that would
run against a real server. Switching is just `--dart-define=USE_MOCK_API=false`
plus an `API_BASE_URL`.

**Errors are values, not exceptions.** Repositories return `Either<Failure, T>`,
so every screen has to handle the failure case. You can't forget it.

**Old responses don't win.** The home feed and reviews keep a request counter,
so if a slow response comes back after a newer one, it's ignored. Checkout
ignores a second tap on "Place order", so you can't order twice.

**Caching.** I wrote my own HTTP cache for this app and later pulled it out
into a package, [dio_policy_cache](https://pub.dev/packages/dio_policy_cache),
which the app now uses. Each endpoint decides how long its data stays fresh
(12 hours for things like categories, 5 minutes for menus, 45 seconds for
search). When you're offline you see the last copy, and everything is wiped
when you sign out.

**Money is stored in pence**, never as doubles.

## Deep links

`tavada://restaurant/<id>`, `tavada://order/<id>` and `tavada://search?q=...`
open the app on the right screen. The same paths work on
`https://tavada.app/...`, and the share button on a restaurant page shares that
link. If you open an order link while signed out, you log in first and then
land on the order.

Each flavour has its own scheme (`tavada-dev`, `tavada-stg`, `tavada`) so all
three can be installed at once. The https links aren't verified App Links
because I don't own the domain, so on Android 12+ they open in the browser
unless you turn on "Open supported links".

To try one on the dev build:

```bash
adb shell am start -a android.intent.action.VIEW -d "tavada-dev://restaurant/mide-lagos"
xcrun simctl openurl booted "tavada-dev://order/17948063"
```

## Tests

There are 191 tests (unit, bloc, widget and a few integration ones), and
GitHub Actions runs them on every push along with a format check and
`flutter analyze`.

I tried to test the things that actually break in apps like this: double
submits, a slow response landing after a newer one, signing out while requests
are still running, deep links for signed-out users, and the cache surviving an
app restart.

```bash
flutter analyze
flutter test
```

## Still to do

A real backend, Google and Apple sign-in (the buttons are there but say "coming
soon"), push notifications, cancelling orders, saved addresses and an iOS
release build.

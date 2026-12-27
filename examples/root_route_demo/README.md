# RxFlare root route minimal demo

This isolated Flutter app tests whether RxWidgetsApp can initialize and navigate to the root path /.

## Run

From this directory:

```bash
flutter pub get
flutter run
```

The default launch uses initialRoute: /.

Run the non-root comparison in a fresh process:

```bash
flutter run --dart-define=INITIAL_ROUTE=/home
```

## Test matrix

1. Launch with the default configuration. The page title must be ROOT ROUTE /.
2. Tap Navigate to /home. The page title must become HOME ROUTE /home.
3. Tap Navigate to /. The page title must return to ROOT ROUTE /.
4. Repeat with INITIAL_ROUTE=/home in a fresh app process.
5. Use Back to verify stack behavior.

The demo resolves `rxflare_router` and `rxflare_core` to the sibling packages in this repository, so it tests the source being fixed rather than a hosted package version.

The app deliberately has no authentication, chat controller, desktop shell, custom route guards, or app-specific navigation code. This keeps the reproduction focused on RxFlare Router.

If the root route fails here, investigate RxFlare Router. If it passes here but fails in GroupIM, compare app startup order, router singleton state, route registration, and route information restoration.


Run the router package tests from `packages/rxflare_router`:

```bash
flutter test test/rx_widgets_app_test.dart
```

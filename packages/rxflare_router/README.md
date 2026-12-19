# rxflare_router

A lightweight Flutter navigation package built on Navigator 2.0 and RxFlare Core.

[![Pub Version](https://img.shields.io/pub/v/rxflare_router.svg)](https://pub.dev/packages/rxflare_router)
[![License](https://img.shields.io/github/license/msfm2018/rxflare)](https://github.com/msfm2018/rxflare/blob/2.1.0/LICENSE)

## Features

- Declarative route registration with `RxRoute`.
- Path matching with named segments such as `/users/:id`.
- Query parameter parsing.
- Optional asynchronous route guards.
- Push, replace, clear-stack, and back navigation.
- Pass page-specific Dart objects as navigation arguments.
- Return a result to the caller when a page is popped.
- A style-agnostic `RxWidgetsApp` based on `WidgetsApp.router`.
- Browser route parsing and URL restoration support through Flutter's Router API.
- Low-level tab-stack state helpers.

This package provides navigation primitives and a Router API integration. It does not include Material or Cupertino page scaffolds, a route code generator, or a declarative nested-route DSL.

## Installation

```bash
flutter pub add rxflare_router
```

Or add the dependencies manually:

```yaml
dependencies:
  flutter:
    sdk: flutter
  rxflare_router: ^2.0.0
  rxflare_core: ^2.0.0
```

Import the package:

```dart
import 'package:flutter/widgets.dart';
import 'package:rxflare_router/rxflare_router.dart';
```

## Define routes and create the app

`RxWidgetsApp` registers the route map and creates a Flutter `WidgetsApp.router`. It is intentionally style-agnostic: it does not create a `MaterialApp` or `CupertinoApp`.

```dart
void main() {
  runApp(
    RxWidgetsApp(
      title: 'Router example',
      initialRoute: '/',
      routes: {
        '/': RxRoute(
          builder: () => const HomePage(),
        ),
        '/users/:id': RxRoute(
          builder: () => const UserPage(),
        ),
      },
    ),
  );
}
```

A route definition contains:

- `builder`: a zero-argument function that returns the page widget.
- `path`: an optional matching pattern. If omitted, the route map key is used.
- `guard`: an optional asynchronous callback. Return `false` to reject navigation.

```dart
RxRoute(
  path: '/profile/:userId',
  builder: () => const ProfilePage(),
  guard: () async {
    return await authService.isSignedIn();
  },
)
```

The route map key is the route name used internally; the `path` value, when supplied, is the URL pattern used for matching.

## Navigate

The package exposes the singleton router as `rxr` (equivalent to `RxRouter.I`).

Push a route:

```dart
await rxr.to('/users/42?tab=posts');
```

Replace the current top route:

```dart
await rxr.off('/login');
```

Clear the current stack and open one route:

```dart
await rxr.offAll('/');
```

Pop the current route:

```dart
rxr.back();
```

A route must match a registered route pattern. If no route matches, `to`, `off`, and `offAll` return `null` without changing the stack. If a route guard returns `false`, navigation is also rejected and the returned future completes with `null`.

The futures returned by `to`, `off`, and `offAll` complete when that page is removed from the stack. Use `back(result: ...)` to return a value to the caller.

## Read route data

For a registered pattern such as `/users/:id`, navigating to `/users/42?tab=posts` exposes the path and query values on the current page:

```dart
final String? userId = rxr.param('id');
final String? tab = rxr.queryItem('tab');

final Map<String, String> pathParameters = rxr.params();
final Map<String, String> queryParameters = rxr.query();
```

Pass a custom object when navigating:

```dart
await rxr.to(
  '/users/42',
  arguments: const User(id: 42, name: 'Ada'),
);
```

Read it from the destination page:

```dart
final user = rxr.args<User>();
```

Arguments are associated with a page instance and removed when that page is popped or replaced/cleared by the router.

## Return a result

A navigation call can await a result from the destination page:

```dart
final String? selected = await rxr.to<String>('/choose');
```

In the destination page, return the value when navigating back:

```dart
rxr.back<String>(result: 'option-a');
```

The waiting future completes with the supplied result. When a page is removed by `off` or `offAll`, its pending result is completed with `null`.

## Route matching

The matcher compares URL path segments with each registered route pattern.

- Static segments must match exactly.
- A segment beginning with `:` captures one path segment as a named parameter.
- The number of path segments must match.
- Query parameters are parsed separately from the URI and are available through `query()` and `queryItem()`.

Example:

```dart
'/users/:id': RxRoute(
  builder: () => const UserPage(),
),

// /users/42?tab=posts
// param('id')      -> '42'
// queryItem('tab') -> 'posts'
```

The current matcher does not implement wildcard segments, optional path segments, nested route configuration, or automatic type conversion of path parameters. Captured path and query values are strings.

## Guards

A guard is an asynchronous `Future<bool> Function()` attached to a route:

```dart
'/admin': RxRoute(
  builder: () => const AdminPage(),
  guard: () async => authService.isAdmin(),
),
```

The guard runs before the route is pushed or replaces the current stack. Returning `false` cancels that navigation. The guard does not itself redirect; implement any redirect by calling the router from your application logic.

## Browser URLs and Router API

`RxWidgetsApp` uses Flutter's `WidgetsApp.router`, `RouteInformationParser`, and `RouterDelegate`. The parser reads incoming route information as a URI string, and the delegate restores the current route as a path plus query string.

For web applications, configure your hosting server to serve the Flutter application for application routes (for example, enable history API fallback). Server rewrite rules are deployment-specific and are not configured by this package.

The router synchronizes registered route paths and query parameters with route information. Browser back/forward behavior depends on Flutter's Router integration and the app's navigation stack.

## Tabs and custom stacks

The router exposes low-level tab-stack helpers:

```dart
final router = RxRouter.I;

router.initTabIfNeeded(0, [
  RxPage(
    name: '/',
    pageId: 'home-tab-root',
  ),
]);

router.switchTab(0);
```

- `initTab(index, pages)` creates or replaces the stack for a tab index.
- `initTabIfNeeded(index, pages)` creates the stack only if it does not already exist.
- `switchTab(index)` changes `activeTabIndex`.
- `RxRouterDelegate(customStack: someRxState)` can be used when an application manages a dedicated page stack.

These are low-level stack-management APIs. The default `RxWidgetsApp` delegate renders the router's root `memPages` stack; applications that need a custom tab navigator should wire a custom stack/delegate into their own Router setup.

## App configuration

`RxWidgetsApp` forwards common `WidgetsApp.router` configuration, including:

- `title`, `onGenerateTitle`, and `color`.
- `builder`.
- `locale`, `supportedLocales`, and localization delegates/resolution callbacks.
- `routeInformationProvider` and `backButtonDispatcher`.
- `shortcuts`, `actions`, and `restorationScopeId`.
- Debug overlays and semantics options.

Use your own widget and design system for page UI. The package's `RxPageRoute` currently uses a simple fade transition.

## API overview

| API | Purpose |
|---|---|
| `rxr` / `RxRouter.I` | Access the router singleton |
| `RxRouter.register(routes)` | Register route definitions |
| `RxRoute` | Define a page builder, path pattern, and optional guard |
| `rxr.to(path, arguments: ...)` | Push a route and await its result |
| `rxr.off(path, arguments: ...)` | Replace the top route |
| `rxr.offAll(path, arguments: ...)` | Clear the active stack and open a route |
| `rxr.back(result: ...)` | Pop and optionally return a result |
| `rxr.param(key)` / `rxr.params()` | Read path parameters |
| `rxr.queryItem(key)` / `rxr.query()` | Read query parameters |
| `rxr.args<T>()` | Read the current page's custom argument |
| `RxWidgetsApp` | Create a style-agnostic Router application |
| `RxRouterDelegate` | Connect a router stack to Flutter Navigator |
| `RxPage` | Represent a page instance in a stack |

## Compatibility

This release is `rxflare_router 2.0.0` and depends on `rxflare_core ^2.0.0`. The package uses Flutter's Navigator 2.0 / Router APIs.

## License

MIT. See the [repository license](https://github.com/msfm2018/rxflare/blob/2.1.0/LICENSE).

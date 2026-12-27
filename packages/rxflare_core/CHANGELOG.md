# Changelog

## [2.1.2] - 2026-12-27

### Fixed

- `RxFuture`: treat a cache as stale when `staleTime` is zero, including
  timestamps within the same clock tick, so stale-while-revalidate runs
  immediately as configured.
- `RxEventBus`: parallel dispatch re-checks live listener membership before
  invoking each callback. A callback removed by an earlier listener, including
  listeners removed by `clearAll()`, is no longer invoked later in the same
  dispatch.

## [2.1.1] 

### Fixed

- `RxComputed`: preserve refresh requests triggered by dependency changes during recomputation, then recompute until the dependency state is stable.
- `RxState.runAsyncWithStatus`: always run the final loading callback and preserve the original async operation error when status callbacks also throw.



- `RxEventBus`: sticky events with a `null` payload are now delivered to late
  subscribers. Sticky lookup checks whether the event key exists instead of
  treating a stored `null` value as if no event had been cached.



- `RxFuture` dependency subscriptions no longer emit an initial refresh while
  being registered. This prevents a duplicate constructor request and ensures
  `skipInitialRequest: true` is respected; subsequent dependency changes still
  trigger forced refreshes.



- `RxFuture`: force refreshes are no longer silently dropped when the request
  concurrency limit is reached. The newest pending refresh starts when a
  cancelled request actually completes, including loaders that do not stop
  immediately after their `CancelToken` is cancelled.
- `RxFuture.isRequesting` remains true while a cancelled loader is still
  occupying a request slot, and `cancel()` also clears a queued refresh.

## [2.1.0] - 2026-12-18

### Fixed

- `RxEventBus`: `once()` listeners (and any listener that unregisters itself)
  no longer throw `ConcurrentModificationError` during the default parallel
  dispatch. Previously this left the bus permanently stuck: every later event
  was silently dropped.
- `RxEventBus`: events with the same priority are now delivered in publish order
  (the queue used the non-stable `List.sort`, which reordered events once the
  backlog grew). The processing flag is always released, even on unexpected
  errors, and errors from async sticky callbacks are now caught.
- `RxState.listenWhere` now honors the predicate for every value type (it was
  ignored for non-`Map` values). **Behavior change:** for `Map` values it no
  longer emits `null` when the predicate fails; it simply does not emit.
- `RxState.updateField` works for `Map<String, int>`, `Map<int, String>` and
  other non-`dynamic` maps (it threw a cast `TypeError`), and accepts `null`
  values for nullable maps.
- Listener notification is now safe against listeners that add/remove listeners
  or dispose the state during a notification (previously duplicate calls or a
  `RangeError`). A throwing listener no longer prevents the remaining listeners
  from running; the first error is rethrown afterwards. The same applies to
  `batch()` flushing, where a throwing listener used to drop the notifications
  of every remaining state.
- `effect()`: if the first run throws, the effect is disposed before the error
  is rethrown instead of leaking its subscriptions.
- `watch()`: reactive reads inside the callback no longer become dependencies.
- Mutating helpers (`RxList.add/addAll/insert/remove/removeAt/removeWhere`,
  `RxSet.add/remove`, `RxState<bool>.toggle`, `RxState<List>.add/remove`) no
  longer subscribe the surrounding `Rx`/`effect`/`computed` to the state they
  modify, which could cause endless re-runs.
- `RxState.runAsync` no longer crashes with a null-check error for a negative
  `retryCount`.
- `Rx` widget reconciles its subscriptions even when the builder throws.
- `RxMap[key] = value` for a **new** key now also notifies whole-map listeners.

### Added

- `RxMap.remove`, `RxMap.clear`, `RxMap.containsKey`, `RxMap.length`.
- `watch(..., distinct: true)` to skip callbacks when the derived value is
  unchanged.
- `RxDI.isRegistered<T>()`, `RxDI.reset()` (handy in test `setUp`) and the typed
  `RxDINotFoundException` (still an `Exception`).

## [2.0.0] - 2026-11-17

### Breaking Changes

- Split the project into a modular multi-package architecture:
  - `rxflare_core` — Reactive state management and core functionality.
  - `rxflare_router` — Routing and navigation.
  - `rxflare_i18n` — Internationalization and localization.
  - `rxflare` — Unified umbrella package.
- Removed deprecated APIs and legacy aliases, including `RxObjMgr` and `RxParent`.
- Moved `RxStack` into `rxflare_core`, focusing on dependency tracking rather than routing.

### Reactive API

- Introduced `.rx` as the primary reactive extension for creating `RxState<T>` instances.
- Deprecated legacy `.obs` and collection extensions while retaining backward compatibility.
- Introduced strongly typed reactive collection extensions:
  - `.rxList` — Reactive lists (`RxList<T>`).
  - `.rxMap` — Reactive maps (`RxMap<K, V>`).
  - `.rxSet` — Reactive sets (`RxSet<T>`).
  - `.rxMapD` — Reactive JSON maps (`RxMap<String, dynamic>`).
  - `.rxListMap` — Reactive lists of JSON objects (`RxList<Map<String, dynamic>>`).
- Added `toggle()` for reactive boolean state.
- Added collection utility methods for `RxState<List<T>>`, including `add()`, `remove()`, `contains()`, `length`, `isEmpty`, and `isNotEmpty`.
- Added semantic type aliases: `RxValue<T>`, `RxStore<T>`, and `RxNotifier<T>`.

#### API Migration

| Legacy API (Deprecated) | Recommended API (2.0) |
|---|---|
| `count.obs` | `count.rx` |
| `list.obsList` | `list.rxList` |
| `map.obsMap` | `map.rxMap` |
| `set.obsSet` | `set.rxSet` |
| `map.obsMapD` | `map.rxMapD` |
| `list.obsListMap` | `list.rxListMap` |



### Added

- Introduced `effect(fn)` for reactive side effects with automatic dependency tracking; returns a disposal function.
- Introduced `watch(sources, callback)` for observing reactive values and responding to changes; returns a disposal function.
- Added `batch` for grouping multiple reactive updates.
- Added `untracked` for executing code without collecting reactive dependencies.
- Added `MIGRATION.md` with migration instructions.
- Documented reactive update and refresh timing.

### Architecture

- Separated state management, routing, and internationalization into independent packages.
- Improved internal modularity and maintainability.
- Updated package dependencies and public API organization.

### Migration

See [MIGRATION.md](MIGRATION.md) for breaking changes, API replacements, and migration instructions.



## [1.8.3] - 2026-11-11

### Added
- Added `batch(fn)` to group multiple reactive writes so listeners / `Rx`
  widgets are notified only once when the outermost batch ends. This restores
  efficient multi-update coalescing after the 1.8.2 switch to synchronous
  `setState` refresh.
- Added `untracked(fn)` to read reactive values without registering
  dependencies on the current `RxStack` context.
- Restored deprecated type aliases for migration:
  - `RxObjMgr` → `RxDI`
  - `RxParent` → `RxProvider`
  Both are marked `@Deprecated` and will be removed in 2.0.

### Changed
- `RxState.refresh()` and field notifications now go through the same batch
  scheduler, so manual `refresh()` inside `batch` is also deferred.
- Clarified `Rx` refresh docs: synchronous `setState` when safe, post-frame
  when called during build/layout/paint; prefer `batch` for multi-writes.

### Docs / CI
- Unified language of recent CHANGELOG entries and fixed the outdated
  `scheduleMicrotask` comment on `Rx.refresh`.
- CI workflow now targets `main` / `master` and runs `flutter analyze` +
  `flutter test` (with a dry-run publish step).

## [1.8.2] - 2026-11-10

### Added
- Added `RxPagedList<T>` for large, backend-paginated datasets:
  - Lazy page loading with configurable `pageSize`, `prefetch` and
    `maxConcurrent`.
  - LRU page cache (`maxCachedPages`); pages currently observed by an `Rx`
    are never evicted.
  - Index-level reactivity: reading `list[i]` inside `Rx` rebuilds only that
    row when its page loads or `updateAt()` is called.
  - Loading / error states via `statusAt()` and `errorAt()`, with manual
    `retryPage()`.
  - Duplicate request prevention and generation-based protection against
    stale responses after `invalidate()`.
  - Both known-total and infinite-scroll modes.
- Added `updateAt()` for updating a cached item, and `invalidate()` for
  clearing the cache and reloading.

### Changed
- `Rx` now refreshes synchronously via `setState` instead of
  `scheduleMicrotask`. When a refresh is requested during the build/layout
  phase it is deferred to a post-frame callback.
  Rebuilds now happen within a single `tester.pump()`; code that relied on the
  previous microtask timing may need adjusting.


## [1.8.1] - 2026-10-31
### Fixed
- 修复 `RxFuture` 与 `RxState` 重复维护 `_disposed` 状态的问题

## [1.8.0] - 2026-10-26

### Added
- Added `RxWidgetsApp`, a style-agnostic wrapper around `WidgetsApp.router` for the RxFlare routing system

### Removed
- Removed `rx_material_app.dart` (`RxMaterialApp`); apps should use `RxWidgetsApp` and provide Material theming/localization at the application level


## [1.7.3] - 2026-10-21
### Fixed
- Fixed example
## [1.7.2] - 2026-10-21
### Fixed
- Fixed example
## [1.7.1] - 2026-10-21
### Fixed
- Fixed example
## [1.7.0] - 2026-10-09
### Added
```dart
//[obx] is the responsive packaging component of [Rx].
///
///will automatically listen to all [rx state]/`. OBS` variables accessed in [builder].
///Automatically trigger local refresh when these variables change.


class Obx extends Rx {
 ///Create a responsive component with * * automatic dependency tracking * *.
  const Obx(super.builder, {super.key});

///Create a * * responsive component that manually specifies a dependency * * (advanced usage).
  const Obx.custom({
    required super.builder,
    required super.deps,
    super.key,
  }) : super.custom();
}    



/// ==============================
/// Boolean Enhancements for RxState
/// ==============================

/// Provides additional utility methods for `RxState<bool>`.
///
/// Example:
/// ```dart
/// final isExpanded = false.rx;
/// isExpanded.toggle(); // value becomes true
/// ```
extension RxBoolExtension on RxState<bool> {
  /// Toggles the boolean value and triggers UI update.
  ///
  /// Returns the new boolean value.
  bool toggle() {
    value = !value;
    return value;
  }
}

```
## [1.6.7] - 2026-08-09

### Fixed

- Fixed several internationalization (i18n) issues
  - Improved system locale synchronization
  - Fixed locale fallback and regional language matching
  - Improved JSON translation loading and merging
  - Fixed plural translation parsing and parameter replacement issues
  - Improved reactive UI updates after language changes

### Improved

- Enhanced `RxLocale` stability and lifecycle handling
- Improved compatibility with more device locale configurations

## [1.6.6] - 2026-08-06

### Added
- **Internationalization (i18n) support** with `RxLocale`
  - Automatic system language detection (follows device locale)
  - Reactive translation with `.tr` and `.trParams`
  - Built-in fallback mechanism (exact match → language match → English)
  - Support for a wide range of languages and regional variants (zh_CN, zh_TW, zh_HK, en_US, en_GB, ja, ko, de, fr, es, pt_BR, etc.)
  - Lightweight implementation with zero third-party dependencies
  - Fully integrated with RxFlare's reactive system (auto rebuild on language change)

## [1.6.5] - 2026-07-25

### Added
- Added  demo exampleRoute


## [1.6.4] - 2026-06-18

### Added
- Added `RxState.runAsyncWithStatus()` for async state updates with loading and error handling.
- Added `RxState.runAsync()` with configurable retry logic and loading/error callbacks.

## [1.6.3] - 2026-06-12
### fixed log
## [1.6.2] - 2026-06-12

### Added
- Added `off(path, {arguments})` method to `RxRouter` to replace the current route with a new one.
- Added `offAll(path, {arguments})` method to `RxRouter` to clear the entire navigation stack and push a new root route.

### Changed
- Improved navigation stack management for declarative routing (Navigator 2.0).
## [1.6.1] - 2026-06-09

### Added

* Added `RxComputedExtensions`
  * Introduced `.v` shorthand for accessing `RxComputed.value`
  * Added `.current` alias for improved readability

* Added typed computed helper functions
  * `rxBool()` for creating `RxComputed<bool>`
  * `rxInt()` for creating `RxComputed<int>`
  * `rxString()` for creating `RxComputed<String>`
  * `rxDouble()` for creating `RxComputed<double>`

* Simplified computed value declarations
  * Reduces boilerplate when creating common computed types
  * Improves code readability and consistency with existing reactive APIs
## [1.6.0] - 2026-06-08

### Added

* Added `RxWidgetsApp` — a convenient wrapper for `MaterialApp.router`
  * Automatically registers routes (`rxr.register`)
  * Automatically calls `ensureInitialized()`
  * No need to manually configure `routerDelegate` and `routeInformationParser`
  * Forwards most `MaterialApp.router` properties (`theme`, `builder`, `localizationsDelegates`, etc.)
  * Makes routing setup as simple as GoRouter

* Added `RxEventBus.once()`
  * Registers a one-time event listener
  * Automatically unregisters after the first event is received

### Breaking Changes
* Renamed several public APIs:
* `RxObjMgr` → `RxDI`
* `RxParent` → `RxProvider`
* `RxHiter` → `RxMatcher`
* `RxRes` → `RxResult`
* `RxDef` → `RxRoute`

### Improved

* Improved API naming consistency across routing, dependency injection, and event modules
* Updated public API names to better align with common Flutter ecosystem conventions

### Example

```dart
return Rx(() => RxWidgetsApp(
  routes: AppRoutes.routes,
  initialRoute: "/",
  theme: ThemeData(...),
  darkTheme: ThemeData(...),
  themeMode: ThemeMode.light,
  // ... other properties
));

## [1.5.4] - 2026-06-02

### Added

* Added semantic and reactive query APIs for `RxList`:

  * `filter(bool Function(T) test)` → alias of `where`, improves readability for search scenarios
  * `maybeFirst(bool Function(T) test)` → safe nullable query
  * `find(bool Function(T) test)` → semantic alias of `firstWhere`
  * `findIndex(bool Function(T) test)` → index lookup with reactivity support

* Added reactive-safe batch update APIs:

  * `updateWhere(bool Function(T) test, T Function(T) update)`
  * `replaceWhere(bool Function(T) test, T newValue)`



## [1.5.3] - 2026-05-29

### Added
* Added list mutation APIs to improve usability and reactivity consistency:
  - `addAll(Iterable<T> items)`  
  - `insert(int index, T item)`  
  - `remove(T item) -> bool`  
  - `removeWhere(bool Function(T) test)`  
  - `clear()`  
  - `map<R>(R Function(T) toElement)`

### Behavior
* All mutating methods create a new `List<T>` instance to ensure reactive updates.
* `map()` preserves reactive context via `RxStack.register(this)`.

### Notes
* These APIs are designed for reactive state management scenarios where immutability is required for change detection.

## [1.5.2] - 2026-05-28
### Updated
* Upgraded `flutter_lints` to ^6.0.0 for improved code analysis.

## [1.5.1] - 2026-05-27

### Added
* **SafeComputed**: Introduced a safe computed wrapper to prevent crashes from runtime exceptions
  - Gracefully captures errors during computation
  - Separates `value` and `error` states for UI handling
  - Preserves last valid value when computation fails

### Improved
* **RxComputed Stability**:
  - Prevented potential re-entrant computation issues using internal lock
  - Improved dependency tracking consistency during rapid updates
* **Type Safety Enhancements**:
  - Improved nullable handling in computed states
  - Reduced unsafe casting patterns
* **Reactive UI Updates**:
  - Improved reactivity consistency when accessing nested/computed values

### Fixed
* Fixed potential self-dependency issue in computed (recursive dependency bug)
* Fixed unnecessary multiple rebuilds triggered by error state updates
* Fixed edge cases where computed could enter inconsistent state after exceptions

### Internal
* Refactored SafeComputed implementation for better separation of concerns
* Minor code cleanup and documentation improvements
## [1.5.0] - 2026-05-13

### Added
* **DevTools Extension**: Added a complete RxFlare State Monitoring Panel
  - Real-time viewing of all `RxState` (active status + current value)
  - Support for viewing `Computed` properties
  - Support for viewing DI Singletons
  - Added **Disposed** state tracking with visual distinction (marked in red)
* **DevTools Debugging Enhancements**:
  - `RxDI.initDevTools()` service extension registration
  - Improved `getDebugSnapshot()` with structured data support
  - `unregisterRx` + destroyed history recording functionality
* **Example Code**: Complete demo page (`HomePage`) with create, update, and destroy RxState demonstrations
* **RxFlare Inspector**: Standalone DevTools extension UI with auto-refresh (2-second polling)

### Improved
* More robust error handling and data formatting in `getDebugSnapshot()`
* Optimized `RxState` registration and disposal flow
* Enhanced DevTools panel display logic (status color coding, better readability)

### Fixed
* Data structure parsing issues in DevTools Extension
* Duplicate service extension registration problem


## [1.4.5] - 2026-05-11

### Added
* Introduced unified reactive extensions
## [1.4.5] - 2026-05-11
### Added
* Introduced unified reactive extensions:
* .rx → RxState
* .rxMap → RxMap
* .rxList → RxList
* .rxSet → RxSet
* Added convenient collection shortcuts:
* obsMapD for Map<String, dynamic> reactive mapping
### Improvement
* Improved developer ergonomics for reactive object creation
* Simplified common usage patterns for Map/List/Set observables
```
final user = {"name": "Tom", "age": 18}.rxMapD;

Rx(() {
  return Text(user["name"]); 
});

final todos = ["a", "b"].rxList();

todos[0] = "c";
```
## [1.4.4] - 2026-05-11
### Development package classification optimization

## [1.4.3] - 2026-05-10

### Added & Improved
*  Enhanced RxFuture with debounce, throttle, polling, and retry capabilities.
```
final userRx = RxFuture<User>(
  () => api.getUser(),
  debounce: Duration(milliseconds: 300),    // Debounce
  throttle: Duration(seconds: 1),           // Throttle
  maxRetries: 3,                            // Auto retry 3 times
  retryDelay: Duration(seconds: 1),         // Retry delay
  pollInterval: Duration(seconds: 10),      // Poll every 10 seconds
);


void main() {
  WidgetsFlutterBinding.ensureInitialized();
  
  // ========== Global RxFuture Configuration ==========
  RxFuture.globalOnError = (error, stack) {
    // 1. Unified logging
    // print("🌐 Global RxFuture error: $error\n$stack");
    
    // 2. Unified Toast / Dialog
    // print("Request failed: ${error.toString()}");
    
    // 3. Handle special cases (e.g. 401 token expiration)
    // if (error.toString().contains("401")) { ... }
  };

  runApp(const MyApp());
}
```
## [1.4.2] - 2026-05-10

### Added
* Improved examples and documentation.
* Added RxAutoDispose mixin – easily manage resource lifecycle by mixing into StatefulWidget.
```
class _UserPageState extends State<UserPage> with RxAutoDispose {
  final count = 0.rx;
  late final RxFuture<User> userFuture;

  @override
  void initState() {
    super.initState();

    userFuture = RxFuture(() async { ... }).autoDispose(this);

    count.listen((v) => print(v)).autoDispose(this);
  }

  @override
  Widget build(BuildContext context) { ... }
}
```
## [1.4.1] - 2026-05-09

### Improved

* Optimized route registration mechanism.
* Removed path parameter to make route registration cleaner and simpler.
* Enhanced RxFuture state listening.
* Added listenState() method to listen for internal state changes of RxFuture.
* Supported state transitions:
* loading → done
* loading → error
* Other state switches


* Useful for actively refreshing the UI when state changes.

## [1.4.0] - 2026-05-08

### Added

*  RxCollections Enhancement: Introduced RxList, RxSet, and rx_map to simplify collection state management through immutable updates.

* RxList：
* Supports native List syntax: read via [] and modify via [] =
* Automatic reactivity: add, removeAt, updateAt operations automatically create new List instances and trigger updates.

* 示例：
```
Dart
  final todos = RxList<String>(["Learn Flutter"]);
  todos.add("Build app"); // 自动触发 UI 刷新
  todos[0] = "Master Flutter"; // 运算符重载支持
```

## [1.3.1] - 2026-04-28

### Added

* Introduced RxBuilder widget: a standard StatelessWidget wrapper for reactive partial UI updates.

* 
```
Dart
RxBuilder(
  builder: (context) => Text('当前计数: ${count.value}'),
)
```
## [1.3.0] - 2026-04-25

### Added


*  Introduced new reactive routing system RxRouter: A Navigator 2.0 based routing solution driven by RxState.

### Key Features:

*  Multi-stack management (global root stack + independent tab stacks)
*  Unified declarative and imperative API (rxr.to('/path'), rxr.back())
*  Dynamic path matching (/user/:id) and query parameter parsing
*  Route guards (async interceptors for auth, permission control, etc.)
*  Strongly typed arguments passing with automatic lifecycle management
*  Asynchronous result callback (to<T>() returns Future<T?>)
*  Full Web support (browser URL sync)
*  Built-in KeepAliveWrapper for better Tab page state preservation

## [1.2.0] - 2026-04-18
### Added
* New generic extension RxAnyExtension<T> – convert any object to RxState<T> using .rx:
  ```dart
  final user = User().rx;
  final count = 1.rx;
  ```
* Unified .rx usage, reducing redundant extensions for primitive types.

## [1.1.9] - 2026-04-08
* Improved documentation readability.

## [1.1.8] - 2026-04-07
* Completed API documentation comments.
* Improved documentation readability.

## [1.1.7] - 2026-04-07
* Fixed errors in example code.

## [1.1.6] - 2026-04-07
* Completed the example project.

## [1.1.5] - 2026-04-05
* Optimized nested dependency handling logic.
  ```dart
  RxA(() {
    RxB(() {
      // Nested dependency support
    });
  });
  ```

## [1.1.4] -2026-04-01

* Added examples for updating list fields and map fields.

# Changelog

## [1.1.3] - 2026-03-28
* Fixed analyzer warnings to improve package health.
* Improved type safety in `rx_get`.
* Cleaned up documentation comments for better IDE support.

## [1.1.1] - 2026-03-21
### Changed
* Updated core reactive logic and improved performance.

## [1.0.0] - 2026-03-18
### Added
* Added listen interface to support data change listening.
* Official stable release of version 1.0.0.

## [0.0.4] - 2026-03-10
* Improved and optimized demo code.

## [0.0.3] - 2026-03-05
### Added
* Added core reactive components：`rx_event_simple`, `rx_future`, `RxValue<T>`, `RxStore<T>`, `RxNotifier<T>`。
* Added custom demo project.

## [0.0.1] - 2025-06-04
* Initial release of rxflare.

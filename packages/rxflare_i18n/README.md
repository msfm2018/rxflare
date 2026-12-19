# rxflare_i18n

Reactive localization for Flutter applications, built on RxFlare Core.

[![Pub Version](https://img.shields.io/pub/v/rxflare_i18n.svg)](https://pub.dev/packages/rxflare_i18n)
[![License](https://img.shields.io/github/license/msfm2018/rxflare)](https://github.com/msfm2018/rxflare/blob/2.1.0/LICENSE)

## Features

- Reactive current locale exposed as `RxLocale.current`.
- System-locale matching against an application-defined supported-locale list.
- Manual language switching and an option to resume following the system locale.
- Translation lookup with parameter substitution and fallback.
- Lightweight plural templates with exact-number, `zero`, `one`, and `other` branches.
- JSON translation loading from Flutter assets.
- Optional locale persistence callback.
- Locale string conversion helpers and a basic RTL-language check.

This package provides localization state and translation lookup. It does not provide a code generator or automatically persist user preferences.

## Installation

```bash
flutter pub add rxflare_i18n
```

Or declare dependencies manually:

```yaml
dependencies:
  flutter:
    sdk: flutter
  rxflare_i18n: ^2.0.0
  rxflare_core: ^2.0.0
```

Import the APIs:

```dart
import 'package:flutter/widgets.dart';
import 'package:rxflare_core/rxflare_core.dart';
import 'package:rxflare_i18n/rxflare_i18n.dart';
```

## Initialize

Call `RxLocale.init()` once during application startup, after Flutter binding initialization (normally before `runApp`).

```dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();

  RxLocale.init(
    supported: const [
      Locale('en'),
      Locale('zh', 'CN'),
      Locale('zh', 'TW'),
      Locale('ja'),
    ],
    initialLocale: const Locale('en'),
    followSystem: true,
    translations: {
      'en': {
        'app_title': 'My application',
        'hello': 'Hello {name}',
      },
      'zh_CN': {
        'app_title': '我的应用',
        'hello': '你好，{name}',
      },
      'ja': {
        'app_title': 'マイアプリ',
        'hello': 'こんにちは、{name}',
      },
    },
  );

  runApp(const MyApp());
}
```

### Locale selection

- `supported` defines the locales supported by the application. If omitted, the package uses its built-in default list.
- `initialLocale`, when supplied, is first resolved against `supported`: exact language-and-country match first, then language-only match, then the first supported locale.
- If `initialLocale` is omitted, the system locale is used for the initial resolution.
- `followSystem: true` (the default) immediately synchronizes to the current system locale during initialization and continues tracking later system locale changes. Therefore, the system locale can override the supplied `initialLocale` when it is supported.
- `followSystem: false` keeps the resolved `initialLocale` (or resolved system locale when no initial locale is supplied) until the application changes it.

For example, if the system locale is `zh_TW` and only `zh` is supported, the language-only match is selected.

## Translate text

Use `RxLocale.tr`:

```dart
final title = RxLocale.tr('app_title');

final greeting = RxLocale.tr(
  'hello',
  params: {'name': 'Ada'},
);
```

Or use the String extension:

```dart
final title = 'app_title'.tr;
final greeting = 'hello'.trParams({'name': 'Ada'});
```

Translation lookup falls back in this order:

1. Language-and-country key, such as `zh_cn`.
2. Language-only key, such as `zh`.
3. English (`en`).
4. The original key if no translation is found.

Language keys are normalized to lowercase and hyphens are converted to underscores. Parameter placeholders use the `{name}` form and are replaced with supplied string values.

## Reactive locale updates

`RxLocale.current` is an `RxState<Locale>`. Reading the locale through `RxLocale.locale` or `RxLocale.current.value` inside an RxFlare reactive observer establishes a dependency, so the observer is updated when the locale changes.

```dart
Rx(
  () => Text(
    'app_title'.tr + ' — ' + 'hello'.trParams({'name': 'Ada'}),
  ),
);
```

Change the locale manually:

```dart
RxLocale.setLocale(const Locale('zh', 'CN'));
```

Calling `setLocale` disables system following and marks the locale as manual. To resume system tracking:

```dart
RxLocale.followSystem();
```

Useful properties:

- `RxLocale.locale`: current `Locale`.
- `RxLocale.current`: reactive `RxState<Locale>`.
- `RxLocale.supportedLocales`: unmodifiable supported-locale list.
- `RxLocale.isFollowingSystem`: whether system changes are followed.
- `RxLocale.isManual`: inverse of `isFollowingSystem`.
- `RxLocale.isRTL`: basic RTL check for `ar`, `fa`, `he`, `ur`, and `ps`.

## Plural translations

Plural templates are stored in the same translation maps and detected by the `,plural,` marker.

```dart
RxLocale.init(
  supported: const [Locale('en')],
  initialLocale: const Locale('en'),
  followSystem: false,
  translations: {
    'en': {
      'cart_items':
          '{count,plural,=0{Your cart is empty}=1{One item}other{{count} items}}',
    },
  },
);

final empty = RxLocale.trPlural('cart_items', 0);
final one = RxLocale.trPlural('cart_items', 1);
final many = RxLocale.trPlural('cart_items', 4);
```

The lightweight parser supports exact integer branches such as `=0`, plus `zero`, `one`, and `other`. It is not a full ICU MessageFormat implementation; locale-specific CLDR categories such as `few` and `many` are not evaluated.

Additional placeholders can be supplied:

```dart
final message = RxLocale.trPlural(
  'cart_items',
  4,
  params: {'count': '4'},
);
```

If no plural template exists for the key, `trPlural` falls back to the ordinary translation and supplies `count` as a parameter. For a plural template, `params['count']`, when provided, controls the displayed count text; the numeric argument selects the plural branch.

## Load JSON translation assets

A JSON bundle is a flat object whose values must be strings. The filename (without its extension) determines the language key. For example, `assets/i18n/zh_CN.json` is loaded as `zh_cn`.

`assets/i18n/en.json`:

```json
{
  "app_title": "My application",
  "hello": "Hello {name}",
  "cart_items": "{count,plural,=0{Your cart is empty}=1{One item}other{{count} items}}"
}
```

Declare the assets in `pubspec.yaml`:

```yaml
flutter:
  assets:
    - assets/i18n/
```

Load one or more bundles after initialization:

```dart
await RxLocale.loadJsonBundle('assets/i18n/en.json');
await RxLocale.loadJsonBundles([
  'assets/i18n/zh_CN.json',
  'assets/i18n/ja.json',
]);
```

By default, `merge: true` merges loaded entries into the existing translations for that language. Pass `merge: false` to replace that language's ordinary and plural translation maps.

Non-string JSON values are ignored. Invalid JSON, an unsupported top-level JSON shape, or asset loading errors are reported with `debugPrint`; they are not rethrown to the caller.

## Persist the selected locale

The package does not choose a storage provider. Assign `onSaveLocale` to integrate your preferred persistence solution:

```dart
RxLocale.onSaveLocale = (locale) {
  // Save the locale using your own storage layer.
  // Example value: RxLocale.localeToString(locale)
};
```

Restore a saved value before initialization:

```dart
final savedLocale = RxLocale.localeFromString('zh_CN');

RxLocale.init(
  supported: const [Locale('en'), Locale('zh', 'CN')],
  initialLocale: savedLocale,
);
```

- `localeToString(Locale('zh', 'CN'))` returns `zh_CN`.
- `localeFromString('zh-CN')` and `localeFromString('zh_CN')` return `Locale('zh', 'CN')`.

The application is responsible for reading and writing the saved value.

## Lifecycle

Call `RxLocale.dispose()` when the localization service is no longer needed (for example, in isolated tests or when tearing down an application-level owner). It removes the system locale observer, disposes the reactive locale state, clears translations, resets the save callback, and returns the service to its uninitialized state.

After disposal, call `RxLocale.init()` before using `RxLocale.current`, `RxLocale.locale`, or translation methods.

## API overview

| API | Description |
|---|---|
| `RxLocale.init(...)` | Initialize supported locales, translations, and system-following behavior |
| `RxLocale.tr(key, params: ...)` | Translate a string and replace parameters |
| `RxLocale.trPlural(key, count, params: ...)` | Resolve a supported plural template |
| `RxLocale.loadJsonBundle(path, merge: ...)` | Load one JSON asset |
| `RxLocale.loadJsonBundles(paths, merge: ...)` | Load multiple JSON assets sequentially |
| `RxLocale.setLocale(locale)` | Set a locale and stop following the system |
| `RxLocale.followSystem()` | Resume following the system locale |
| `RxLocale.localeToString(locale)` | Serialize a locale |
| `RxLocale.localeFromString(value)` | Parse a language or language-country string |
| `RxLocale.dispose()` | Remove observers and clear service state |

String extensions: `'key'.tr`, `'key'.trParams(params)`, and `'key'.trPlural(count, params: ...)`.

## Compatibility

This release is `rxflare_i18n 2.0.0` and depends on `rxflare_core ^2.0.0`.

## License

MIT. See the [repository license](https://github.com/msfm2018/rxflare/blob/2.1.0/LICENSE).

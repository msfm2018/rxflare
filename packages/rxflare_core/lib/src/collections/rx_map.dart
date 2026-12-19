import '../core/rx_state.dart';
import '../core/rx_stack.dart';

/// A reactive implementation of [Map] that extends [RxState].
///
///
/// This class provides fine-grained reactivity for map operations:
/// - Key-based read tracking (`map[key]`)
/// - Key-based update tracking (`map[key] = value`)
/// - Immutable updates (internally copies map on mutation)
///
///
/// Typical usage:
/// ```dart
/// final map = RxMap<String, int>({'a': 1});
///
/// print(map['a']); // tracked read
/// map['a'] = 2;    // triggers reactive update for key 'a'
/// ```
///
///
/// Key features:
/// - Reactive key access tracking
/// - Immutable update model (new Map created on mutation)
/// - Field-level notification support
class RxMap<K, V> extends RxState<Map<K, V>> {
  /// Creates a reactive map with an initial value.
  ///
  /// Optional parameters:
  /// - [id]: optional identifier for debugging or registry
  /// - [name]: optional human-readable name
  RxMap(
    Map<K, V> initial, {
    super.id,
    super.name,
  }) : super(Map<K, V>.of(initial));

  /// Gets the value associated with [key].
  ///
  /// This access is tracked reactively:
  /// - The current reactive context subscribes to this map
  /// - The specific [key] is registered for fine-grained updates
  ///
  /// Returns `null` if the key does not exist or value is null.
  V? operator [](K key) {
    RxStack.register(this);
    RxStack.registerField(this, key);

    return value[key];
  }

  /// Sets the [newValue] for the given [key].
  ///
  /// Behavior:
  /// - Compares old and new values using [deepEquals]
  /// - If unchanged, no update is triggered
  /// - Otherwise, a new Map instance is created (immutability guarantee)
  /// - Only listeners subscribed to this [key] are notified
  ///
  /// Adding a **new** key changes the map's shape, so whole-map readers
  /// (`length`, `containsKey`, iterating `value`) are notified as well.

  void operator []=(K key, V newValue) {
    if (isDisposed) return;

    final current = rawValue;
    final isNewKey = !current.containsKey(key);

    if (!isNewKey && deepEquals(current[key], newValue)) return;

    final newMap = Map<K, V>.of(current);
    newMap[key] = newValue;

    if (isNewKey) {
      Object? firstError;
      StackTrace? firstStackTrace;

      try {
        value = newMap;
      } catch (error, stackTrace) {
        firstError = error;
        firstStackTrace = stackTrace;
      }

      try {
        notifyField(key);
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
      }

      if (firstError != null) {
        Error.throwWithStackTrace(firstError, firstStackTrace!);
      }
    } else {
      // 修改已有字段，只触发字段级通知。
      updateFieldValue(newMap, key);
    }
  }

  /// Removes [key] and returns its value, or `null` if it was not present.
  ///
  /// Notifies whole-map listeners and listeners of [key].
  V? remove(K key) {
    if (isDisposed) return null;

    final current = rawValue;
    if (!current.containsKey(key)) return null;

    final removed = current[key];
    final newMap = Map<K, V>.of(current)..remove(key);

    Object? firstError;
    StackTrace? firstStackTrace;

    try {
      value = newMap;
    } catch (error, stackTrace) {
      firstError = error;
      firstStackTrace = stackTrace;
    }

    try {
      notifyField(key);
    } catch (error, stackTrace) {
      firstError ??= error;
      firstStackTrace ??= stackTrace;
    }

    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace!);
    }

    return removed;
  }

  /// Removes every entry. Notifies whole-map listeners and listeners of every
  /// key that was removed. Does nothing if the map is already empty.
  void clear() {
    if (isDisposed) return;

    final current = rawValue;
    if (current.isEmpty) return;

    final keys = current.keys.toList();

    Object? firstError;
    StackTrace? firstStackTrace;

    try {
      value = <K, V>{};
    } catch (error, stackTrace) {
      firstError = error;
      firstStackTrace = stackTrace;
    }

    for (final key in keys) {
      try {
        notifyField(key);
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
      }
    }

    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace!);
    }
  }

  /// Whether [key] is present. Tracked per key (and for the map as a whole).
  bool containsKey(K key) {
    RxStack.registerField(this, key);
    return value.containsKey(key);
  }

  /// Number of entries. Tracked as a whole-map read.
  int get length => value.length;
}

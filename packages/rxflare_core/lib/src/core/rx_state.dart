import 'package:flutter/foundation.dart';

import 'rx_stack.dart';
import '../utils/rx_debug.dart';
import 'base_.dart';
import 'rx_batch.dart';

int _rxStateCounter = 0;

/// [RxState] is the core unit of reactive state.
///
/// It encapsulates a value of type [T] and provides:
/// - Automatic dependency tracking
/// - Fine-grained updates for Map and List fields
/// - Efficient change propagation with minimal updates
class RxState<T> implements Disposable {
  /// Unique identifier for debugging or tracking updates in [listenWithId].
  final dynamic id;
  bool _disposed = false;

  /// A human-readable name, mainly used for logging and debugging output.
  final String? name;
  T _value;
  final List<void Function(dynamic)> _listeners = [];
  final List<void Function(dynamic)> _listenersWithId = []; //  with id
  final Map<dynamic, List<void Function(dynamic)>> _fieldListeners = {};

  /// Creates a reactive state.
  /// [id] is optional and defaults to a new [Object].
  /// [name] is optional and defaults to "RxState#`<index>`".
  RxState(this._value, {dynamic id, String? name})
      : id = id ?? Object(),
        name = name ?? "RxState#$_rxStateCounter" {
    _rxStateCounter++;
  }

  /// Whether this state has been disposed.
  bool get isDisposed => _disposed;

  /// Reads the current value without registering a reactive dependency.
  @protected
  T get rawValue => _value;

  bool deepEquals(dynamic a, dynamic b) {
    if (a is Map && b is Map) return mapEquals(a, b);
    if (a is List && b is List) return listEquals(a, b);
    return a == b;
  }

  /// Gets the current value and automatically triggers dependency tracking in [RxStack].
  T get value {
    if (_disposed) {
      RxDebug.log("Warning: Accessing disposed RxState(${name ?? id})");
    }
    RxStack.register(this);
    return _value;
  }

  /// Internal setter that updates the value and notifies all global listeners.
  /// Returns true if the value actually changed.
  ///
  /// When inside [batch], notification is deferred until the outermost batch ends.
  bool _setValue(T newValue) {
    if (!deepEquals(_value, newValue)) {
      _value = newValue;
      RxBatch.scheduleState(this);
      return true;
    }
    return false;
  }

  /// Internal setter used for field-level updates (Map/List).
  /// It updates the value and only notifies listeners bound to the specified field.
  /// Returns true if the value actually changed.
  ///
  /// When inside [batch], notification is deferred until the outermost batch ends.
  bool _setFieldValue(T newValue, dynamic field) {
    if (!deepEquals(_value, newValue)) {
      _value = newValue;
      RxBatch.scheduleField(this, field);
      return true;
    }
    return false;
  }

  @protected
  bool updateFieldValue(T newValue, dynamic field) {
    if (_disposed) {
      RxDebug.log('RxState: update after dispose');
      return false;
    }

    return _setFieldValue(newValue, field);
  }

  /// Updates the value and notifies only the specified fields.
  ///
  /// The underlying value is updated once, then each affected field is
  /// scheduled for notification. Global listeners are not notified.
  ///
  /// When inside [batch], field notifications are deferred and deduplicated.
  @protected
  bool updateFieldsValue(T newValue, Iterable<dynamic> fields) {
    if (_disposed) {
      RxDebug.log('RxState: update after dispose');
      return false;
    }

    if (!deepEquals(_value, newValue)) {
      _value = newValue;

      for (final field in fields) {
        RxBatch.scheduleField(this, field);
      }

      return true;
    }

    return false;
  }

  /// Sets a new value. If the new value is different from the current one
  /// according to [deepEquals], it triggers global listeners.
  set value(T newValue) {
    if (_disposed) {
      RxDebug.log("Warning: Setting value on disposed RxState(${name ?? id})");
      return;
    }
    _setValue(newValue);
  }

  /// Internal update used by computed or framework-level mechanisms.
  /// It updates the value and triggers global listeners if the value changes.
  @protected
  void internalUpdate(T newValue) {
    if (_disposed) return;
    _setValue(newValue);
  }

  /// Gets a specific field or index from a collection.
  ///
  /// If [T] is a [Map], [field] represents the key.
  /// If [T] is a [List], [field] represents an integer index.
  /// Calling this method registers a field-level dependency, so only changes
  /// to that specific field will trigger updates.
  dynamic getItem(dynamic field) {
    if (_disposed) return null;
    RxStack.register(this);
    RxStack.registerField(this, field);

    if (_value is Map) {
      return (_value as Map)[field];
    } else if (_value is List && field is int) {
      final list = _value as List;
      if (field >= 0 && field < list.length) {
        return list[field];
      }
    }

    return null;
  }

  // /// Updates the entire state or attempts a type-conversion update.
  // ///
  // /// Supports automatic conversion between `double` and `int`
  // /// (with a precision loss warning when applicable).
  // @protected
  // void update(dynamic newValue) {
  //   if (_disposed) return;
  //   final current = _value;

  //   // 1. Exact type match
  //   if (newValue is T) {
  //     _setValue(newValue);
  //     return;
  //   }

  //   // 2. Numeric compatibility (using num for simplicity)
  //   if (current is num && newValue is num) {
  //     dynamic converted;

  //     if (current is double) {
  //       converted = newValue.toDouble();
  //     } else if (current is int) {
  //       if (newValue is double) {
  //         RxDebug.log(
  //           " RxState(${name ?? id}): double → int precision may be lost: $newValue",
  //         );
  //       }
  //       converted = newValue.toInt();
  //     }

  //     _setValue(converted as T);
  //     return;
  //   }

  //   // 3. Type mismatch
  //   RxDebug.log(
  //     '[Type Error] RxState(${name ?? id}): '
  //     'Cannot assign ${newValue.runtimeType} to ${current.runtimeType}',
  //   );
  // }
  @protected
  void update(dynamic newValue) {
    if (_disposed) return;
    final current = _value;

    // 1. Exact type match
    if (newValue is T) {
      _setValue(newValue);
      return;
    }

    // 2. Numeric compatibility
    if (current is num && newValue is num) {
      late final T converted;

      if (T == double) {
        converted = newValue.toDouble() as T;
      } else if (T == int) {
        // Wasm 安全写法：通过数值判断是否有小数部分，不依赖运行时类型
        if (newValue != newValue.truncateToDouble()) {
          RxDebug.log(
            " RxState(${name ?? id}): double → int precision may be lost: $newValue",
          );
        }
        converted = newValue.toInt() as T;
      } else {
        // T 是 num 或其他不支持自动转换的数字类型
        RxDebug.log(
          '[Type Error] RxState(${name ?? id}): '
          'Cannot assign ${newValue.runtimeType} to ${current.runtimeType}',
        );
        return;
      }

      _setValue(converted);
      return;
    }

    // 3. Type mismatch
    RxDebug.log(
      '[Type Error] RxState(${name ?? id}): '
      'Cannot assign ${newValue.runtimeType} to ${current.runtimeType}',
    );
  }

  /// Updates a specific key in a Map or an index in a List.
  ///
  /// [field]: Map key or List index.
  /// [newValue]: New value to assign.
  /// [mapCopier]: Optional typed Map copier. Provide this when the Map's
  /// runtime generic type cannot be preserved by the default copier, such as
  /// [Map<String, int>] or [Map<int, String>].
  void updateField<K extends Object>(
    K field,
    Object? newValue, {
    Map Function(Map source)? mapCopier,
  }) {
    if (_disposed) return;
    final current = _value;
    if (current == null) {
      RxDebug.log("RxState(${name ?? id}) is null, cannot update field $field");
      return;
    }

    if (current is Map && current.containsKey(field)) {
      final oldFieldValue = current[field];
      if (deepEquals(oldFieldValue, newValue)) return;

      final copy = mapCopier?.call(current) ??
          _copyMap(current, allowNullValues: newValue == null);

      if (identical(copy, current)) {
        throw ArgumentError(
          'mapCopier must return a new Map instance; mutating the current '
          'Map would invalidate previous snapshots.',
        );
      }

      if (copy is! T) {
        throw UnsupportedError(
          'RxState(${name ?? id}): Cannot safely copy Map field $field. '
          'The copied Map type ${copy.runtimeType} is incompatible with $T. '
          'Provide mapCopier that returns the correctly typed Map.',
        );
      }

      copy[field] = newValue;
      _setFieldValue(copy as T, field);
      return;
    }

    // if (current is Map && current.containsKey(field)) {
    //   final oldFieldValue = current[field];
    //   if (deepEquals(oldFieldValue, newValue)) return;

    //   final copy = _copyMap(current, allowNullValues: newValue == null);
    //   copy[field] = newValue;

    //   if (copy is T) {
    //     // Preferred path: swap in an updated copy (keeps old snapshots intact).
    //     _setFieldValue(copy as T, field);
    //   } else {
    //     // The exact runtime type of the map (e.g. Map<String, int> or
    //     // Map<int, String>) cannot be rebuilt generically, so a copy would
    //     // fail the cast to T. Update in place and notify the field instead.
    //     current[field] = newValue;
    //     RxBatch.scheduleField(this, field);
    //   }

    //   return;
    // }

    if (current is List && field is int) {
      if (field < 0 || field >= current.length) {
        RxDebug.log(" List index out of range: $field");
        return;
      }
      final oldItem = current[field];
      if (deepEquals(oldItem, newValue)) return;

      final newList = (current as List).toList();
      newList[field] = newValue;
      _setFieldValue(newList as T, field);

      return;
    }

    // Fallback: full replacement
    if (newValue is T) {
      _setValue(newValue); // ✅ 不是 field
    }
  }

  /// Copies [source], keeping the most specific runtime type we can express
  /// without knowing its type arguments.
  static Map _copyMap(Map source, {required bool allowNullValues}) {
    if (!allowNullValues && source is Map<String, Object>) {
      return Map<String, Object>.of(source);
    }
    if (source is Map<String, dynamic>) {
      return Map<String, dynamic>.of(source);
    }
    return Map<dynamic, dynamic>.of(source);
  }

  /// Adds a field-level listener.
  ///
  /// Supports any key type such as int, String, or Object.
  /// These listeners are triggered only when the specified field changes.
  // void addFieldListener(dynamic field, void Function(dynamic) listener) {
  //   if (_disposed) return;
  //   // _fieldListeners.putIfAbsent(field, () => []).add(listener);
  //   final list = _fieldListeners.putIfAbsent(field, () => []);
  //   if (!list.contains(listener)) {
  //     list.add(listener);
  //   }
  // }
  void addFieldListener(dynamic field, void Function(dynamic) listener) {
    if (_disposed) return;

    final list = _fieldListeners.putIfAbsent(field, () => []);

    if (!list.contains(listener)) {
      list.add(listener);
    }
  }

  /// Removes a field-level listener.
  ///
  /// If the listener list becomes empty, the field entry will be removed
  /// to reduce memory usage.
  void removeFieldListener(dynamic field, void Function(dynamic) listener) {
    final fieldListeners = _fieldListeners[field];
    if (fieldListeners != null) {
      fieldListeners.remove(listener);
      // Clean up empty listener lists to reduce memory usage
      if (fieldListeners.isEmpty) {
        _fieldListeners.remove(field);
      }
    }
  }

  /// Notifies all listeners registered for a specific field.
  ///
  /// Prefer going through [RxBatch.scheduleField] so that [batch] works.
  @protected
  void notifyField(dynamic field) {
    RxBatch.scheduleField(this, field);
  }

  /// Notifies registered fields matching [predicate].
  ///
  /// Collection subclasses use this for structural mutations that affect a
  /// range of keys or indexes. Notifications still respect [batch].
  @protected
  void notifyFieldsWhere(bool Function(dynamic field) predicate) {
    final fields = _fieldListeners.keys
        .where(predicate)
        .toList(growable: false);
    Object? firstError;
    StackTrace? firstStack;

    for (final field in fields) {
      try {
        RxBatch.scheduleField(this, field);
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStack ??= stackTrace;
      }
    }

    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStack!);
    }
  }

  /// Immediately notifies field listeners (used by the batch flusher).
  ///
  /// Intended for [RxBatch] and framework internals; app code should prefer
  /// [updateField] / [value] / [refresh].
  void notifyFieldNow(dynamic field) {
    final ls = _fieldListeners[field]?.toList();

    if (ls != null && ls.isNotEmpty) {
      dynamic fieldValue;

      if (_value is Map) {
        fieldValue = (_value as Map)[field];
      } else if (_value is List && field is int) {
        final list = _value as List;

        if (field >= 0 && field < list.length) {
          fieldValue = list[field];
        }
      }

      // One failing listener must not prevent the others from being notified;
      // the first error is rethrown once everyone has had their turn.
      Object? firstError;
      StackTrace? firstStack;
      for (final listener in ls) {
        try {
          listener(fieldValue);
        } catch (e, s) {
          if (firstError == null) {
            firstError = e;
            firstStack = s;
          }
        }
      }
      if (firstError != null) {
        Error.throwWithStackTrace(firstError, firstStack!);
      }
    }
  }

  /// Immediately notifies global listeners (used by the batch flusher).
  ///
  /// Intended for [RxBatch] and framework internals; app code should prefer
  /// [value] / [refresh].
  void notifyListenersNow() {
    _notifyListeners(id);
  }

  /// Adds a global listener.
  ///
  /// The listener will be triggered whenever the entire state changes.
  void addListener(void Function(dynamic) listener) {
    if (_disposed) return;
    if (!_listeners.contains(listener)) {
      _listeners.add(listener);
    }
  }

  /// Adds a listener that also receives the state id.
  ///
  /// Useful for distinguishing the origin of updates in complex systems.
  @protected
  void addListenerWithId(void Function(dynamic) listener) {
    if (_disposed) return;
    if (!_listenersWithId.contains(listener)) {
      _listenersWithId.add(listener);
    }
  }

  /// Executes an asynchronous action and updates the state.
  ///
  /// Provides loading and error callbacks for common async scenarios
  /// such as loading data from APIs, databases, or local files.
  ///
  /// Example:
  /// ```dart
  /// await songs.runAsyncWithStatus(
  ///   asyncAction: repo.loadMusic,
  ///   onLoading: (loading) => isLoading.value = loading,
  ///   onError: (error) => debugPrint(error.toString()),
  /// );
  /// ```
  Future<void> runAsyncWithStatus({
    required Future<T> Function() asyncAction,
    void Function(bool loading)? onLoading,
    void Function(Object error)? onError,
  }) async {
    if (_disposed) return;

    Object? firstError;
    StackTrace? firstStack;

    try {
      onLoading?.call(true);
      final result = await asyncAction();
      if (!_disposed) update(result);
    } catch (error, stack) {
      firstError = error;
      firstStack = stack;
      RxDebug.log(
        "RxState(${name ?? id}) runAsync error: $error\\n$stack",
      );

      try {
        onError?.call(error);
      } catch (callbackError, callbackStack) {
        // A status callback must not hide the failure from the async action.
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: callbackError,
            stack: callbackStack,
            library: 'rxflare_core',
            context: ErrorDescription('while notifying RxState onError'),
          ),
        );
      }
    } finally {
      try {
        onLoading?.call(false);
      } catch (callbackError, callbackStack) {
        if (firstError == null) {
          firstError = callbackError;
          firstStack = callbackStack;
        } else {
          // Preserve the original operation error when the final status
          // callback also fails.
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: callbackError,
              stack: callbackStack,
              library: 'rxflare_core',
              context: ErrorDescription(
                'while notifying RxState onLoading(false)',
              ),
            ),
          );
        }
      }
    }

    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStack!);
    }
  }

  /// Executes an asynchronous action with automatic retry support.
  ///
  /// The action will be retried when an exception is thrown.
  ///
  /// - [retryCount] Number of retry attempts.
  /// - [retryDelay] Delay between retry attempts.
  /// - Set [retryCount] to `0` to disable retries.
  ///
  /// Example:
  /// ```dart
  /// await songs.runAsync(
  ///   asyncAction: repo.loadMusic,
  ///   retryCount: 3,
  ///   retryDelay: Duration(seconds: 1),
  /// );
  /// ```
  Future<void> runAsync({
    required Future<T> Function() asyncAction,
    void Function(bool loading)? onLoading,
    void Function(Object error)? onError,
    int retryCount = 3,
    Duration retryDelay = const Duration(seconds: 2),
  }) async {
    // A negative count would skip the loop entirely and end in `throw null!`.
    final retries = retryCount < 0 ? 0 : retryCount;

    await runAsyncWithStatus(
      onLoading: onLoading,
      onError: onError,
      asyncAction: () async {
        Object? lastError;

        for (int attempt = 1; attempt <= retries + 1; attempt++) {
          try {
            RxDebug.log("⏳ [${name ?? id}] attempt $attempt/${retries + 1}");

            return await asyncAction();
          } catch (e) {
            lastError = e;

            if (attempt > retries) {
              RxDebug.log(
                "❌ [${name ?? id}] failed after ${retries + 1} attempts: $e",
              );
              rethrow;
            }

            RxDebug.log("⚠️ [${name ?? id}] retry after error: $e");

            await Future.delayed(retryDelay);
          }
        }

        throw lastError!;
      },
    );
  }

  /// Binds a listener to the state.
  ///
  /// [onUpdate] is called whenever the value changes.
  /// Returns a function that cancels the binding.
  void Function() bind(void Function(T value) onUpdate) {
    if (_disposed) return () {};

    void wrapper(dynamic _) => onUpdate(_value);

    _listeners.add(wrapper);

    bool cancelled = false;
    return () {
      if (!cancelled) {
        _listeners.remove(wrapper);
        cancelled = true;
      }
    };
  }

  /// Listens to value changes and immediately emits the current value.
  ///
  /// Returns a function that cancels the subscription.
  void Function() listen(void Function(T value) onData) {
    if (_disposed) return () {};

    void wrapper(dynamic _) => onData(_value);

    _listeners.add(wrapper);

    // Immediately emit current value once. If it throws, roll back the
    // registration because the caller never receives the cancellation handle.
    try {
      onData(_value);
    } catch (_) {
      _listeners.remove(wrapper);
      rethrow;
    }

    bool disposed = false;
    return () {
      if (!disposed) {
        _listeners.remove(wrapper);
        disposed = true;
      }
    };
  }

  // count.listenWithId((v, id) {
  //   print("value: $v, from: $id");
  // });
  /// Listens to value changes and provides both value and state id.
  ///
  /// Useful when you need to know the origin of updates in complex systems.
  void Function() listenWithId(
    void Function(T value, dynamic id) onData,
  ) {
    if (_disposed) return () {};

    void wrapper(dynamic id) => onData(_value, id);

    _listenersWithId.add(wrapper);

    // Immediately emit current state once. Roll back registration if the
    // callback throws before the caller can receive its disposer.
    try {
      onData(_value, id);
    } catch (_) {
      _listenersWithId.remove(wrapper);
      rethrow;
    }

    bool cancelled = false;
    return () {
      if (!cancelled) {
        _listenersWithId.remove(wrapper);
        cancelled = true;
      }
    };
  }

  /// Conditional listener.
  ///
  /// Only emits when the provided test function returns true.
  void Function() listenWhere(
    bool Function(dynamic item) test,
    void Function(dynamic item) onData,
  ) {
    if (_disposed) return () {};

    void wrapper(dynamic _) {
      final current = _value;
      if (test(current)) onData(current);
    }

    _listeners.add(wrapper);

    // Initial trigger. Do not retain a listener when its first invocation
    // throws before the caller can receive the cancellation handle.
    try {
      wrapper(_value);
    } catch (_) {
      _listeners.remove(wrapper);
      rethrow;
    }

    bool cancelled = false;
    return () {
      if (!cancelled) {
        _listeners.remove(wrapper);
        cancelled = true;
      }
    };
  }

  /// Listens to a specific key in a Map or index in a List.
  ///
  /// Only triggers when the targeted field changes.
  void Function() listenByKey(
    dynamic key,
    void Function(dynamic value) onData,
  ) {
    if (_disposed) return () {};

    void wrapper(dynamic value) => onData(value);

    addFieldListener(key, wrapper);

    // Initial value
    dynamic fieldValue;

    if (_value is Map) {
      fieldValue = (_value as Map)[key];
    } else if (_value is List && key is int) {
      final list = _value as List;
      if (key >= 0 && key < list.length) {
        fieldValue = list[key];
      }
    }

    try {
      onData(fieldValue);
    } catch (_) {
      removeFieldListener(key, wrapper);
      rethrow;
    }

    bool cancelled = false;
    return () {
      if (!cancelled) {
        removeFieldListener(key, wrapper);
        cancelled = true;
      }
    };
  }

  /// Removes a global listener.
  void removeListener(void Function(dynamic) listener) {
    _listeners.remove(listener);
  }

  /// Notifies all listeners.
  void _notifyListeners(dynamic id) {
    Object? firstError;
    StackTrace? firstStack;

    void dispatch(List<void Function(dynamic)> registered) {
      if (registered.isEmpty) return;

      // Iterate over a snapshot (newest first, as before) so a listener can
      // add/remove listeners or dispose this state while we are notifying.
      final snapshot = List<void Function(dynamic)>.of(registered);
      // var expectedLength = snapshot.length;
      // var mutated = false;

      for (var i = snapshot.length - 1; i >= 0; i--) {
        final listener = snapshot[i];
        if (!registered.contains(listener)) continue;
        // Only pay for a membership check once the list has actually changed.
        // if (mutated && !registered.contains(listener)) continue;

        try {
          listener(id);
        } catch (e, s) {
          if (firstError == null) {
            firstError = e;
            firstStack = s;
          }
        }

        // if (registered.length != expectedLength) {
        //   // mutated = true;
        //   expectedLength = registered.length;
        // }
      }
    }

    dispatch(_listeners);
    // Notify listeners that also receive the id
    dispatch(_listenersWithId);

    // A failing listener must not starve the others; surface the first error
    // after everyone has been notified.
    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStack!);
    }
  }

  /// Disposes the state and clears all listeners.
  @override
  void dispose() {
    if (_disposed) return;

    _listeners.clear();
    _listenersWithId.clear();
    _fieldListeners.clear();

    _disposed = true;
    RxDebug.log(" RxState(${name ?? id}) has been disposed and cleared");
  }

  /// Manually triggers a refresh.
  ///
  /// Honors [batch]: if called inside a batch, the notification is deferred.
  void refresh() {
    if (_disposed) return;
    RxBatch.scheduleState(this);
  }
}

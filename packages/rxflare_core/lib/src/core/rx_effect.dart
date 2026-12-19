import 'dart:async';

import 'base_.dart';
import 'rx_batch.dart';
import 'rx_stack.dart';
import 'rx_state.dart';
import '../utils/rx_debug.dart';

/// Runs a reactive side-effect that automatically re-executes when its
/// dependencies change.
///
/// Returns a dispose function. Call it to stop the effect.
///
/// Example:
/// ```dart
/// final count = 0.rx;
/// final stop = effect(() {
///   print('count is ${count.value}');
/// });
/// count.value = 1; // prints again
/// stop(); // unsubscribe
/// ```
///
/// Unlike [computed], effects do not produce a readable reactive value; they
/// are for side effects (logging, I/O, imperative Flutter calls).
///
/// Multiple dependency notifications in the same event loop turn (e.g. after
/// [batch]) are coalesced into a single re-run via [scheduleMicrotask].
///
/// If [fn] throws on its first run the error is rethrown to the caller and the
/// effect is disposed first: the caller never receives a stop function in that
/// case, so keeping the subscriptions alive would leak them.
void Function() effect(void Function() fn, {String? name}) {
  final e = _RxEffect(fn, name: name);
  try {
    e._run();
  } catch (_) {
    e.dispose();
    rethrow;
  }
  return e.dispose;
}

class _RxEffect implements Disposable {
  final void Function() fn;
  final String? name;
  final Set<RxState> _deps = {};
  final Map<RxState, Set<dynamic>> _fieldDeps = {};
  bool _disposed = false;
  bool _running = false;
  bool _scheduled = false;

  _RxEffect(this.fn, {this.name});

  void _run() {
    if (_disposed || _running) return;

    _running = true;
    final ctx = RxContext();

    try {
      RxStack.push(ctx);

      try {
        fn();
      } finally {
        // 即使 callback 抛出异常，也必须更新依赖。
        _updateDeps(ctx);
      }
    } finally {
      RxStack.pop();
      _running = false;
    }
  }

  /// Coalesce synchronous multi-dep notifications (typical after [batch]).
  void _refresh([dynamic _]) {
    if (_disposed) return;
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      if (!_disposed) _run();
    });
  }

  void _updateDeps(RxContext ctx) {
    if (_disposed) return;
    final newStates = ctx.states;
    final newFields = ctx.fields;

    // 移除不再使用的 State 依赖。
    for (final dep in _deps.difference(newStates)) {
      dep.removeListener(_refresh);
    }

    // 注册新增的 State 依赖。
    for (final dep in newStates.difference(_deps)) {
      dep.addListener(_refresh);
    }

    _deps
      ..clear()
      ..addAll(newStates);

    // 移除不再使用的字段依赖。
    _fieldDeps.forEach((state, oldFields) {
      final newFs = newFields[state] ?? {};

      for (final field in oldFields.difference(newFs)) {
        state.removeFieldListener(field, _refresh);
      }
    });

    // 注册新增的字段依赖。
    newFields.forEach((state, newFs) {
      final oldFs = _fieldDeps[state] ?? {};

      for (final field in newFs.difference(oldFs)) {
        state.addFieldListener(field, _refresh);
      }
    });

    _fieldDeps
      ..clear()
      ..addAll(newFields);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final dep in _deps) {
      dep.removeListener(_refresh);
    }
    _fieldDeps.forEach((state, fields) {
      for (final field in fields) {
        state.removeFieldListener(field, _refresh);
      }
    });
    _deps.clear();
    _fieldDeps.clear();
    RxDebug.log('RxEffect(${name ?? hashCode}) disposed');
  }
}

/// Watches one or more reactive sources and invokes [callback] when they change.
///
/// [callback] receives the current values. The first call happens immediately
/// unless [immediate] is false.
///
/// Only [sources] is tracked: reactive reads inside [callback] never become
/// dependencies of the watcher.
///
/// By default [callback] runs whenever a dependency of [sources] notifies,
/// even if the derived value is unchanged (so in-place mutated collections
/// still fire). Pass `distinct: true` to skip calls where the new value is `==`
/// to the previous one, e.g. `watch(() => count.value > 5, ..., distinct: true)`
/// fires only when the condition flips.
///
/// Returns a dispose function.
void Function() watch<T>(
  T Function() sources,
  void Function(T value) callback, {
  bool immediate = true,
  bool distinct = false,
}) {
  var first = true;
  late T previous;

  return effect(() {
    final current = sources();
    if (first) {
      first = false;
      previous = current;
      if (immediate) untracked(() => callback(current));
      return;
    }
    if (distinct && previous == current) return;
    previous = current;
    untracked(() => callback(current));
  });
}

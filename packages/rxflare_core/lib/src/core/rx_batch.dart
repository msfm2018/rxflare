import 'rx_state.dart';

/// Internal batching / untracked control for RxFlare.
///
/// - [batch] groups multiple state writes so listeners are notified once
///   after the outermost batch ends (merges updates that would otherwise
///   trigger multiple rebuilds under synchronous [setState]).
/// - [untracked] runs a function without registering reactive dependencies
///   on the current [RxStack] context.
///
/// Note: notifications are coalesced by state and field. A state may still
/// receive both a global update and a field update when a mutation touches both
/// forms of tracking, but the flush is still batched and deduplicated at the
/// state/field level.
class RxBatch {
  static int _depth = 0;

  /// States that had a full-value write in this batch.
  static final Set<RxState> _pendingGlobal = {};

  /// Field-level writes: state → fields.
  static final Map<RxState, Set<dynamic>> _pendingFields = {};
  static bool _untrackedDepth = false;

  /// Whether we are currently inside a [batch] scope.
  static bool get isBatching => _depth > 0;

  /// Whether dependency tracking is currently suppressed.
  static bool get isUntracked => _untrackedDepth;

  /// Runs [fn] while suppressing automatic dependency registration.
  ///
  /// Useful when reading reactive values for logging, side effects, or
  /// conditional logic that should not create a reactive subscription.
  ///
  /// Example:
  /// ```dart
  /// final snapshot = untracked(() => count.value);
  /// ```
  static T untracked<T>(T Function() fn) {
    final prev = _untrackedDepth;
    _untrackedDepth = true;
    try {
      return fn();
    } finally {
      _untrackedDepth = prev;
    }
  }

  /// Runs [fn] inside a batch. Nested batches are supported; notifications
  /// are flushed only when the outermost batch completes.
  ///
  /// Example:
  /// ```dart
  /// batch(() {
  ///   a.value = 1;
  ///   b.value = 2;
  ///   c.value = 3;
  /// }); // listeners notified once
  /// ```
  static T batch<T>(T Function() fn) {
    _depth++;

    late T result;
    Object? callbackError;
    StackTrace? callbackStack;
    try {
      result = fn();
    } catch (error, stack) {
      callbackError = error;
      callbackStack = stack;
    }

    _depth--;

    Object? flushError;
    StackTrace? flushStack;
    if (_depth == 0) {
      try {
        _flush();
      } catch (error, stack) {
        flushError = error;
        flushStack = stack;
      }
    }

    // The callback's exception is the primary failure. Flushing must still
    // notify every pending listener, but a listener error must not replace
    // the exception that caused the batch body to exit.
    if (callbackError != null) {
      Error.throwWithStackTrace(callbackError, callbackStack!);
    }
    if (flushError != null) {
      Error.throwWithStackTrace(flushError, flushStack!);
    }

    return result;
  }

  /// Called by [RxState] when a global (non-field) change occurs.
  static void scheduleState(RxState state) {
    if (_depth > 0) {
      _pendingGlobal.add(state);
      return;
    }
    state.notifyListenersNow();
  }

  /// Called by [RxState] when a field-level change occurs.
  static void scheduleField(RxState state, dynamic field) {
    if (_depth > 0) {
      _pendingFields.putIfAbsent(state, () => <dynamic>{}).add(field);
      return;
    }
    state.notifyFieldNow(field);
  }

  static void _flush() {
    final globals = Set<RxState>.from(_pendingGlobal);
    final fields = Map<RxState, Set<dynamic>>.from(
      _pendingFields.map((k, v) => MapEntry(k, Set<dynamic>.from(v))),
    );
    _pendingGlobal.clear();
    _pendingFields.clear();

    // The pending sets are already cleared, so a listener that throws must not
    // abort the flush: every remaining state would silently miss its update.
    // Notify everything, then rethrow the first error.
    Object? firstError;
    StackTrace? firstStack;
    void guarded(void Function() notify) {
      try {
        notify();
      } catch (e, s) {
        if (firstError == null) {
          firstError = e;
          firstStack = s;
        }
      }
    }

    // Field notifications first (more specific).
    fields.forEach((state, fieldSet) {
      if (state.isDisposed) return;
      for (final f in fieldSet) {
        guarded(() => state.notifyFieldNow(f));
      }
    });

    // Global notifications once per state that had a full-value write.
    for (final state in globals) {
      if (state.isDisposed) continue;
      guarded(state.notifyListenersNow);
    }

    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStack!);
    }
  }
}

/// Runs [fn] without registering reactive dependencies.
///
/// See [RxBatch.untracked].
T untracked<T>(T Function() fn) => RxBatch.untracked(fn);

/// Groups multiple reactive writes so listeners fire once at the end.
///
/// See [RxBatch.batch].
T batch<T>(T Function() fn) => RxBatch.batch(fn);

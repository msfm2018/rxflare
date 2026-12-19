import '../core/rx_state.dart';
import '../core/rx_stack.dart';

/// A reactive list that extends [RxState] and provides fine-grained
/// reactivity on both list-level and index-level access.
///
///
/// This class allows tracking:
/// - Whole list changes (add/remove/replace)
/// - Individual index access tracking
///
/// It is typically used in reactive UI systems where rebuilds
/// should be minimized and only triggered for specific dependencies.
class RxList<T> extends RxState<List<T>> {
  /// Creates a reactive list with an initial value.
  /// Creates a reactive list from a defensive copy of [initial].
  RxList(List<T> initial) : super(List<T>.of(initial));

  /// Replaces the list after a structural mutation and notifies index readers
  /// in the affected range [firstAffectedIndex, lastAffectedIndex). When the
  /// upper bound is omitted, all registered indexes at or after the first
  /// affected index are notified. Whole-list assignments remain global-only.
  void _replaceStructure(
    List<T> newList,
    int firstAffectedIndex, {
    int? lastAffectedIndex,
  }) {
    if (isDisposed || deepEquals(rawValue, newList)) return;

    Object? firstError;
    StackTrace? firstStack;

    try {
      super.value = newList;
    } catch (error, stackTrace) {
      firstError = error;
      firstStack = stackTrace;
    }

    try {
      notifyFieldsWhere(
        (field) =>
            field is int &&
            field >= firstAffectedIndex &&
            (lastAffectedIndex == null || field < lastAffectedIndex),
      );
    } catch (error, stackTrace) {
      firstError ??= error;
      firstStack ??= stackTrace;
    }

    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStack!);
    }
  }

  /// Gets the element at [index].
  ///
  /// This access is tracked by the reactive system, meaning:
  /// - The current Rx dependency will subscribe to this list
  /// - The specific index is also registered for fine-grained updates
  ///
  /// Throws [RangeError] if index is out of bounds.
  // T operator [](int index) {
  //   RxStack.register(this);
  //   RxStack.registerField(this, index);

  //   return value[index];
  // }
  T operator [](int index) {
    RxStack.registerField(this, index);
    return rawValue[index];
  }

  /// Updates the element at [index] with [newValue].
  ///
  /// If the new value is equal to the old value (via [deepEquals]),
  /// no update or notification will be triggered.
  ///
  /// After updating, only listeners subscribed to this index
  /// will be notified via [notifyField].

  void operator []=(int index, T newValue) {
    if (isDisposed) return;
n    final oldValue = rawValue[index];

    if (deepEquals(oldValue, newValue)) {
      return;
    }

    final newList = List<T>.of(rawValue);
    newList[index] = newValue;

    updateFieldValue(newList, index);
  }

  /// Returns a new list containing all elements that satisfy the [test] predicate.
  ///
  /// This method is **reactive** — it registers the current Rx context,
  /// so any changes to the original list will trigger rebuilds in UI.
  List<T> where(bool Function(T element) test) {
    RxStack.register(this);
    return value.where(test).toList();
  }

  /// Returns a new list containing all elements that satisfy the [test] predicate.
  ///
  /// Same as [where], but more semantic for filtering (recommended for search).
  List<T> filter(bool Function(T element) test) {
    RxStack.register(this);
    return value.where(test).toList();
  }

  /// Returns the first element or null if not found.
  ///
  /// Alias of [firstWhereOrNull] for semantic clarity.
  T? maybeFirst(bool Function(T element) test) {
    return firstWhereOrNull(test);
  }

  /// Finds the first element that matches [test].
  ///
  /// Alias of [firstWhere] for more readable API.
  T find(bool Function(T element) test) {
    return firstWhere(test);
  }

  /// Finds the index of the first matching element.
  ///
  /// Returns -1 if not found.
  int findIndex(bool Function(T element) test) {
    RxStack.register(this);
    return value.indexWhere(test);
  }

  /// Updates all elements that satisfy [test] using [update].
  ///
  /// Only triggers update if at least one element changes.
  /// Updates all elements that satisfy [test] using [update].
  ///
  /// Only triggers field-level notifications for indexes whose values
  /// actually changed. Global listeners are not notified.
  void updateWhere(
    bool Function(T element) test,
    T Function(T element) update,
  ) {
    if (isDisposed) return;

    final newList = List<T>.of(rawValue);
    final changedIndexes = <int>[];

    for (int i = 0; i < newList.length; i++) {
      final item = newList[i];

      if (test(item)) {
        final newItem = update(item);

        if (!deepEquals(item, newItem)) {
          newList[i] = newItem;
          changedIndexes.add(i);
        }
      }
    }

    if (changedIndexes.isNotEmpty) {
      updateFieldsValue(newList, changedIndexes);
    }
  }

  /// Replaces all elements that match [test] with [newValue].
  /// Replaces all elements that match [test] with [newValue].
  ///
  /// Only triggers field-level notifications for indexes whose values
  /// actually changed. Global listeners are not notified.
  void replaceWhere(bool Function(T element) test, T newValue) {
    if (isDisposed) return;

    final newList = List<T>.of(rawValue);
    final changedIndexes = <int>[];

    for (int i = 0; i < newList.length; i++) {
      if (test(newList[i])) {
        if (!deepEquals(newList[i], newValue)) {
          newList[i] = newValue;
          changedIndexes.add(i);
        }
      }
    }

    if (changedIndexes.isNotEmpty) {
      updateFieldsValue(newList, changedIndexes);
    }
  }

  /// Safely gets element at [index].
  ///
  /// Returns null if index is out of bounds.
  T? safeIndex(int index) {
    RxStack.register(this);

    if (index < 0 || index >= value.length) return null;

    RxStack.registerField(this, index);
    return value[index];
  }

  /// Returns the first element that satisfies [test].
  ///
  /// This access is tracked reactively so UI can rebuild
  /// when underlying list changes.
  T firstWhere(bool Function(T element) test, {T Function()? orElse}) {
    RxStack.register(this);

    final index = value.indexWhere(test);

    if (index != -1) {
      return value[index];
    }

    if (orElse != null) return orElse();

    throw StateError('No element found');
  }

  T? firstWhereOrNull(bool Function(T) test) {
    RxStack.register(this);

    for (final item in value) {
      if (test(item)) return item;
    }
    return null;
  }

  T singleWhere(bool Function(T) test) {
    RxStack.register(this);
    return value.singleWhere(test);
  }

  int indexWhere(bool Function(T) test) {
    RxStack.register(this);
    return value.indexWhere(test);
  }

  bool contains(T item) {
    RxStack.register(this);
    return value.contains(item);
  }

  /// Updates the value at a specific index.
  ///
  /// This is a convenience wrapper around `[]=` for semantic clarity.
  ///
  /// If [notifyGlobal] is true, global listeners may also be notified
  /// depending on implementation in [RxState].

  void updateAt(int index, T newValue, {bool notifyGlobal = false}) {
    if (isDisposed) return;

    final oldValue = rawValue[index];

    if (deepEquals(oldValue, newValue)) {
      return;
    }

    final newList = List<T>.of(rawValue);
    newList[index] = newValue;

    if (notifyGlobal) {
      // Whole-list replacement intentionally notifies global listeners only.
      value = newList;
    } else {
      updateFieldValue(newList, index);
    }
  }

  /// Adds an [item] to the end of the list.
  ///
  /// This creates a new list instance to maintain immutability guarantees
  /// required by the reactive system.
  void add(T item) {
    if (isDisposed) return;

    final firstNewIndex = rawValue.length;
    final newList = List<T>.of(rawValue)..add(item);

    _replaceStructure(
      newList,
      firstNewIndex,
      lastAffectedIndex: newList.length,
    );
  }

  /// Adds multiple items to the list.
  ///
  /// This creates a new list instance to ensure reactivity.
  void addAll(Iterable<T> items) {
    if (isDisposed) return;

    final firstNewIndex = rawValue.length;
    final newList = List<T>.of(rawValue)..addAll(items);
    if (newList.length == firstNewIndex) return;

    _replaceStructure(
      newList,
      firstNewIndex,
      lastAffectedIndex: newList.length,
    );
  }

  /// Inserts an item at the given index.
  ///
  /// A new list instance is created to trigger reactive updates.
  void insert(int index, T item) {
    if (isDisposed) return;

    final newList = List<T>.of(rawValue)..insert(index, item);
    _replaceStructure(
      newList,
      index,
      lastAffectedIndex: newList.length,
    );
  }

  /// Removes the first occurrence of the given item.
  ///
  /// Returns `true` if the item was removed, otherwise `false`.
  /// A new list instance is assigned if removal succeeds.
  bool remove(T item) {
    if (isDisposed) return false;

    final newList = List<T>.of(rawValue);
    final index = newList.indexOf(item);
    if (index >= 0) {
      newList.removeAt(index);
      _replaceStructure(
        newList,
        index,
        lastAffectedIndex: newList.length + 1,
      );
      return true;
    }
    return false;
  }

  /// Maps each element using the provided function.
  ///
  /// This method also registers the current Rx context
  /// to ensure proper reactive tracking.
  ///
  /// Useful when transforming reactive lists without losing reactivity.
  List<R> map<R>(R Function(T) toElement) {
    RxStack.register(this); // 保持响应式
    return value.map(toElement).toList();
  }

  /// Removes all elements that satisfy the given condition.
  ///
  /// A new list instance is created to notify listeners.
  void removeWhere(bool Function(T) test) {
    if (isDisposed) return;

    final oldLength = rawValue.length;
    final newList = <T>[];
    var firstAffectedIndex = -1;

    for (var index = 0; index < oldLength; index++) {
      final item = rawValue[index];
      if (test(item)) {
        firstAffectedIndex = firstAffectedIndex < 0
            ? index
            : firstAffectedIndex;
      } else {
        newList.add(item);
      }
    }

    if (firstAffectedIndex < 0) return;
    _replaceStructure(
      newList,
      firstAffectedIndex,
      lastAffectedIndex: oldLength,
    );
  }

  /// Clears all elements from the list.
  ///
  /// Resets the list to an empty state and notifies listeners.
  void clear() {
    if (isDisposed) return;

    final oldLength = rawValue.length;
    if (oldLength == 0) return;
    _replaceStructure(<T>[], 0, lastAffectedIndex: oldLength);
  }

  /// Removes the element at [index].
  ///
  /// A new list is created to ensure proper reactive updates.
  ///
  /// Throws [RangeError] if index is out of bounds.
  void removeAt(int index) {
    if (isDisposed) return;

    final newList = List<T>.of(rawValue)..removeAt(index);

    _replaceStructure(
      newList,
      index,
      lastAffectedIndex: newList.length + 1,
    );
  }

  /// Returns the underlying raw list.
  ///
  ///  Note:
  /// Modifying this list directly will NOT trigger reactivity.
  /// Prefer using provided methods like [add], [removeAt], or `[]=` instead.
  List<T> get list => value;

  /// Returns the length of the list.
  ///
  /// Accessing this property is tracked reactively, meaning
  /// UI or computed values depending on length will update automatically.
  int get length {
    RxStack.register(this);
    return value.length;
  }
}

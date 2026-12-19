import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('RxSet', () {
    test('constructor copies the initial set', () {
      final source = <int>{1, 2};
      final set = RxSet<int>(source);

      source.add(3);

      expect(set.value, {1, 2});
      set.dispose();
    });

    test('create and basic getters', () {
      final set = RxSet<int>({1, 2, 3});
      expect(set.length, 3);
      expect(set.isEmpty, isFalse);
      expect(set.isNotEmpty, isTrue);
      expect(set.contains(2), isTrue);
      expect(set.contains(9), isFalse);
    });

    test('add new element notifies', () {
      final set = RxSet<int>({1});
      var count = 0;
      set.bind((_) => count++);

      final added = set.add(2);
      expect(added, isTrue);
      expect(set.contains(2), isTrue);
      expect(set.length, 2);
      expect(count, 1);
    });

    test('add existing element is no-op', () {
      final set = RxSet<int>({1, 2});
      var count = 0;
      set.bind((_) => count++);

      final added = set.add(1);
      expect(added, isFalse);
      expect(set.length, 2);
      expect(count, 0);
    });

    test('remove existing element', () {
      final set = RxSet<int>({1, 2, 3});
      var count = 0;
      set.bind((_) => count++);

      final removed = set.remove(2);
      expect(removed, isTrue);
      expect(set.contains(2), isFalse);
      expect(set.length, 2);
      expect(count, 1);
    });

    test('remove missing element is no-op', () {
      final set = RxSet<int>({1});
      var count = 0;
      set.bind((_) => count++);

      final removed = set.remove(99);
      expect(removed, isFalse);
      expect(count, 0);
    });

    test('mutations after dispose report no change', () {
      final set = RxSet<int>({1, 2});
      set.dispose();

      expect(set.add(3), isFalse);
      expect(set.remove(1), isFalse);
      expect(set.rawValue, {1, 2});
    });

    test('set view is unmodifiable', () {
      final set = RxSet<String>({'a', 'b'});
      final view = set.set;
      expect(view, containsAll(['a', 'b']));
      expect(() => view.add('c'), throwsUnsupportedError);
    });

    test('extension .rxSet', () {
      final set = {1, 2, 3}.rxSet;
      expect(set, isA<RxSet<int>>());
      expect(set.length, 3);
    });

    test('reactivity with effect', () async {
      final set = RxSet<int>({1});
      var runs = 0;

      final stop = effect(() {
        runs++;
        set.length; // track
      });

      expect(runs, 1);
      set.add(2);
      await Future.microtask(() {});
      expect(runs, 2);

      set.remove(1);
      await Future.microtask(() {});
      expect(runs, 3);

      stop();
      set.add(3);
      await Future.microtask(() {});
      expect(runs, 3); // stopped
    });

    test('dispose', () {
      final set = RxSet<int>({1});
      set.dispose();
      expect(set.isDisposed, isTrue);
    });
  });
}

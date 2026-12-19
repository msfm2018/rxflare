import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('RxState core', () {
    test('initial value and value getter', () {
      final state = RxState<int>(10, name: 'count');
      expect(state.value, 10);
      expect(state.isDisposed, isFalse);
      expect(state.name, 'count');
    });

    test('value setter notifies listeners', () {
      final state = RxState<int>(0);
      final values = <int>[];
      final cancel = state.listen((v) => values.add(v));

      // listen immediately emits current value
      expect(values, [0]);

      state.value = 1;
      expect(values, [0, 1]);

      state.value = 2;
      expect(values, [0, 1, 2]);

      cancel();
      state.value = 3;
      expect(values, [0, 1, 2]); // no more updates
    });

    test('same value does not notify (deepEquals)', () {
      final state = RxState<int>(5);
      var count = 0;
      state.bind((_) => count++);

      state.value = 5;
      expect(count, 0);

      state.value = 6;
      expect(count, 1);
    });

    test('bind does not emit immediately', () {
      final state = RxState<String>('hello');
      final values = <String>[];
      state.bind((v) => values.add(v));

      expect(values, isEmpty);
      state.value = 'world';
      expect(values, ['world']);
    });

    test('listen emits current value immediately', () {
      final state = RxState<int>(42);
      final values = <int>[];
      state.listen((v) => values.add(v));
      expect(values, [42]);
    });

    test('dispose stops notifications and marks isDisposed', () {
      final state = RxState<int>(1);
      var count = 0;
      state.bind((_) => count++);

      state.dispose();
      expect(state.isDisposed, isTrue);

      state.value = 99;
      expect(count, 0);
    });

    test('dispose is idempotent', () {
      final state = RxState<int>(1);
      state.dispose();
      state.dispose();
      expect(state.isDisposed, isTrue);
    });

    test('updateField on Map notifies field listeners', () {
      final state = RxState<Map<String, int>>({'a': 1, 'b': 2});
      final fieldUpdates = <String, int>{};
      final globalUpdates = <Map>[];

      state.addFieldListener('a', (v) {
        fieldUpdates['a'] = v as int;
      });
      state.bind((v) => globalUpdates.add(Map<String, int>.from(v)));

      state.updateField(
        'a',
        10,
        mapCopier: (source) =>
            Map<String, int>.of(source.cast<String, int>()),
      );
      expect(fieldUpdates['a'], 10);
      // field update should not notify global listeners by design
      expect(globalUpdates, isEmpty);
      expect(state.value['a'], 10);
      expect(state.value['b'], 2);
    });

    test('updateField on List by index', () {
      final state = RxState<List<int>>([1, 2, 3]);
      int? fieldValue;
      state.addFieldListener(1, (v) => fieldValue = v as int);

      state.updateField(1, 99);
      expect(fieldValue, 99);
      expect(state.value, [1, 99, 3]);
    });

    test('updateField out of range list index is ignored', () {
      final state = RxState<List<int>>([1, 2]);
      state.updateField(5, 100);
      expect(state.value, [1, 2]);
    });

    test('deepEquals for Map and List', () {
      final state = RxState<Map<String, int>>({'x': 1});
      expect(state.deepEquals({'x': 1}, {'x': 1}), isTrue);
      expect(state.deepEquals({'x': 1}, {'x': 2}), isFalse);
      expect(state.deepEquals([1, 2], [1, 2]), isTrue);
      expect(state.deepEquals([1, 2], [2, 1]), isFalse);
      expect(state.deepEquals(1, 1), isTrue);
      expect(state.deepEquals(1, 2), isFalse);
    });

    test('refresh notifies listeners even if value unchanged', () {
      final state = RxState<int>(7);
      var count = 0;
      state.bind((_) => count++);

      state.refresh();
      expect(count, 1);
      expect(state.value, 7);
    });

    test('num type conversion int <-> double', () {
      final intState = 1.rx;
      intState.value = 2; // should convert
      expect(intState.value, 2);

      final doubleState = RxState<double>(1.5);
      doubleState.value = 3; // should convert
      expect(doubleState.value, 3.0);
    });
  });

  group('RxState with batch', () {
    test('batch coalesces multiple writes into one notification', () {
      final a = RxState<int>(0);
      final b = RxState<int>(0);
      var aCount = 0;
      var bCount = 0;
      a.bind((_) => aCount++);
      b.bind((_) => bCount++);

      batch(() {
        a.value = 1;
        a.value = 2;
        b.value = 10;
      });

      expect(aCount, 1);
      expect(bCount, 1);
      expect(a.value, 2);
      expect(b.value, 10);
    });

    test('nested batch flushes only on outermost exit', () {
      final s = RxState<int>(0);
      var count = 0;
      s.bind((_) => count++);

      batch(() {
        s.value = 1;
        batch(() {
          s.value = 2;
        });
        s.value = 3;
      });

      expect(count, 1);
      expect(s.value, 3);
    });
  });

  group('untracked', () {
    test('untracked read does not register dependency in effect', () async {
      final a = RxState<int>(0);
      final b = RxState<int>(0);
      var runs = 0;

      final stop = effect(() {
        runs++;
        // tracked
        a.value;
        // not tracked
        untracked(() => b.value);
      });

      expect(runs, 1);

      b.value = 1;
      await Future.microtask(() {});
      expect(runs, 1); // should not re-run

      a.value = 2;
      await Future.microtask(() {});
      expect(runs, 2);

      stop();
    });
  });
}

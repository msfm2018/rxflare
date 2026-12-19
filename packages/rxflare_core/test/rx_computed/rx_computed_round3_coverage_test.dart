import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  group('RxComputed round-three dependency coverage', () {
    test('switches state dependencies and detaches the stale dependency', () {
      final useFirst = RxState<bool>(true);
      final first = RxState<int>(10);
      final second = RxState<int>(20);
      var computations = 0;

      final result = computed(() {
        computations++;
        return useFirst.value ? first.value : second.value;
      });

      expect(result.value, 10);
      computations = 0;

      useFirst.value = false;
      expect(result.value, 20);
      expect(computations, 1);

      computations = 0;
      first.value = 11;
      expect(computations, 0);

      second.value = 21;
      expect(result.value, 21);
      expect(computations, 1);

      result.dispose();
      useFirst.dispose();
      first.dispose();
      second.dispose();
    });

    test('updates dependencies even when recomputation throws', () {
      final useSecond = RxState<bool>(false);
      final first = RxState<int>(1);
      final second = RxState<int>(2);
      var shouldThrow = false;

      final result = computed(() {
        if (useSecond.value) {
          final value = second.value;
          if (shouldThrow) throw StateError('temporary computation failure');
          return value;
        }
        return first.value;
      });

      expect(result.value, 1);
      shouldThrow = true;
      expect(() => useSecond.value = true, throwsA(isA<StateError>()));

      // The failed evaluation read second, so it must become a dependency.
      shouldThrow = false;
      second.value = 3;
      expect(result.value, 3);

      // The previous branch dependency must have been detached.
      first.value = 10;
      expect(result.value, 3);

      result.dispose();
      useSecond.dispose();
      first.dispose();
      second.dispose();
    });

    test('switches field dependencies and removes the previous field listener', () async {
      final chooseA = RxState<bool>(true);
      final fields = RxState<Map<String, int>>({'a': 1, 'b': 2});
      var computations = 0;

      final result = computed(() {
        computations++;
        return fields.getItem(chooseA.value ? 'a' : 'b') as int;
      });

      expect(result.value, 1);
      computations = 0;

      chooseA.value = false;
      expect(result.value, 2);
      expect(computations, 1);

      computations = 0;
      fields.updateField('a', 10, mapCopier: (source) => Map<String, int>.of(source.cast<String, int>()));
      await _flush();
      expect(computations, 0);

      fields.updateField('b', 20, mapCopier: (source) => Map<String, int>.of(source.cast<String, int>()));
      await _flush();
      expect(result.value, 20);
      expect(computations, 1);

      result.dispose();
      chooseA.dispose();
      fields.dispose();
    });

    test('read-only assignment does not overwrite computed value', () {
      final source = RxState<int>(4);
      final result = computed(() => source.value * 2);

      result.value = 999;
      expect(result.value, 8);

      source.value = 5;
      expect(result.value, 10);

      result.dispose();
      result.dispose();
      source.dispose();
    });

    test('typed helper factories and extension aliases return current value', () {
      final b = rxBool(() => true);
      final i = rxInt(() => 4);
      final s = rxString(() => 'rx');
      final d = rxDouble(() => 2.5);

      expect(b.current, isTrue);
      expect(i.v, 4);
      expect(s.current, 'rx');
      expect(d.v, 2.5);

      b.dispose();
      i.dispose();
      s.dispose();
      d.dispose();
    });

    test('disposing computed detaches dependencies and is idempotent', () async {
      final source = RxState<int>(1);
      var computations = 0;
      final result = computed(() {
        computations++;
        return source.value + 1;
      });

      result.dispose();
      result.dispose();
      computations = 0;
      source.value = 10;
      await _flush();

      expect(computations, 0);
      expect(result.value, 2);
      source.dispose();
    });
    test('reentrant dependency changes are not lost during recomputation', () {
      final source = RxState<int>(0);
      var mutateDuringCompute = false;

      final result = computed(() {
        final value = source.value;
        if (mutateDuringCompute && value == 1) {
          source.value = 2;
        }
        return value;
      });

      mutateDuringCompute = true;
      source.value = 1;

      expect(source.value, 2);
      expect(result.value, 2);

      result.dispose();
      source.dispose();
    });

  });
}

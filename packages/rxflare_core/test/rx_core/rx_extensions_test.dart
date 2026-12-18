import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('Rx extensions (.rx / collections)', () {
    test('int.rx creates RxState', () {
      final s = 10.rx;
      expect(s, isA<RxState<int>>());
      expect(s.value, 10);
      s.value = 20;
      expect(s.value, 20);
    });

    test('String.rx creates RxState', () {
      final s = 'hello'.rx;
      expect(s.value, 'hello');
    });

    test('bool.rx creates RxState', () {
      final s = true.rx;
      expect(s.value, isTrue);
      s.value = false;
      expect(s.value, isFalse);
    });

    test('double.rx creates RxState', () {
      final s = 3.14.rx;
      expect(s.value, 3.14);
    });

    test('List.rxList', () {
      final list = <int>[1, 2, 3].rxList;
      expect(list, isA<RxList<int>>());
      expect(list.value, [1, 2, 3]);
    });

    test('Map.rxMap', () {
      final map = <String, int>{'a': 1}.rxMap;
      expect(map, isA<RxMap<String, int>>());
      expect(map['a'], 1);
    });

    test('Set.rxSet', () {
      final set = <String>{'x', 'y'}.rxSet;
      expect(set, isA<RxSet<String>>());
      expect(set.contains('x'), isTrue);
    });
  });

  group('computed', () {
    test('computed derives from dependencies', () async {
      final a = 1.rx;
      final b = 2.rx;
      final sum = computed(() => a.value + b.value);

      expect(sum.value, 3);

      a.value = 10;
      await Future.microtask(() {});
      expect(sum.value, 12);

      b.value = 5;
      await Future.microtask(() {});
      expect(sum.value, 15);
    });

    test('computed does not recompute when unrelated state changes', () async {
      final a = 1.rx;
      final other = 0.rx;
      var computeCount = 0;

      final c = computed(() {
        computeCount++;
        return a.value * 2;
      });

      expect(c.value, 2);
      final initialCount = computeCount;

      other.value = 99;
      await Future.microtask(() {});
      expect(computeCount, initialCount);

      a.value = 5;
      await Future.microtask(() {});
      expect(c.value, 10);
      expect(computeCount, greaterThan(initialCount));
    });
  });

  group('effect', () {
    test('effect re-runs on dependency change', () async {
      final count = 0.rx;
      final logs = <int>[];

      final stop = effect(() {
        logs.add(count.value);
      });

      expect(logs, [0]);

      count.value = 1;
      await Future.microtask(() {});
      expect(logs, [0, 1]);

      count.value = 2;
      await Future.microtask(() {});
      expect(logs, [0, 1, 2]);

      stop();
      count.value = 3;
      await Future.microtask(() {});
      expect(logs, [0, 1, 2]);
    });

    test('effect dispose stops further runs', () async {
      final s = 0.rx;
      var runs = 0;
      final stop = effect(() {
        runs++;
        s.value;
      });
      expect(runs, 1);
      stop();
      s.value = 1;
      await Future.microtask(() {});
      expect(runs, 1);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('effect', () {
    test('runs immediately and on dependency change', () async {
      final a = 0.rx;
      final seen = <int>[];
      final stop = effect(() {
        seen.add(a.value);
      });
      expect(seen, [0]);
      a.value = 1;
      await Future<void>.delayed(Duration.zero);
      expect(seen, [0, 1]);
      stop();
      a.value = 2;
      await Future<void>.delayed(Duration.zero);
      expect(seen, [0, 1]);
    });

    test('batch coalesces effect runs', () async {
      final a = 0.rx;
      final b = 0.rx;
      var runs = 0;
      effect(() {
        a.value;
        b.value;
        runs++;
      });
      expect(runs, 1);
      batch(() {
        a.value = 1;
        b.value = 2;
      });
      // effect re-runs are coalesced via scheduleMicrotask
      await Future<void>.delayed(Duration.zero);
      expect(runs, 2);
    });
  });

  test('effect reconciles dependencies when a branch changes', () async {
    final chooseA = true.rx;
    final a = 0.rx;
    final b = 0.rx;
    final seen = <int>[];

    final stop = effect(() {
      seen.add(chooseA.value ? a.value : b.value);
    });

    expect(seen, [0]);
    chooseA.value = false;
    await Future<void>.delayed(Duration.zero);
    expect(seen, [0, 0]);

    a.value = 1;
    await Future<void>.delayed(Duration.zero);
    expect(seen, [0, 0], reason: 'the old branch must be unsubscribed');

    b.value = 2;
    await Future<void>.delayed(Duration.zero);
    expect(seen, [0, 0, 2]);
    stop();
  });

  test('effect feedback settles without synchronous recursive execution', () async {
    final value = 0.rx;
    var runs = 0;

    final stop = effect(() {
      final current = value.value;
      runs++;
      // Start feedback only after the initial dependency collection.
      if (runs > 1 && current < 3) value.value = current + 1;
    });

    value.value = 1;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(value.value, 3);
    expect(runs, 4);
    stop();
  });

  test('a throwing initial effect releases its dependencies', () {
    final value = 0.rx;
    var runs = 0;

    expect(
      () => effect(() {
        value.value;
        runs++;
        throw StateError('initial effect failed');
      }),
      throwsA(isA<StateError>()),
    );

    value.value = 1;
    expect(runs, 1, reason: 'failed initial effects must be disposed');
  });

  test('effect that disposes itself does not restore dependencies', () async {
    final value = 0.rx;
    late void Function() stop;
    var runs = 0;

    stop = effect(() {
      final current = value.value;
      runs++;
      if (current == 1) stop();
    });

    value.value = 1;
    await Future<void>.delayed(Duration.zero);
    value.value = 2;
    await Future<void>.delayed(Duration.zero);
    expect(runs, 2);
  });

  group('watch', () {
    test('callback receives values', () async {
      final a = 1.rx;
      final values = <int>[];
      final stop = watch(() => a.value, values.add);
      expect(values, [1]);
      a.value = 5;
      await Future<void>.delayed(Duration.zero);
      expect(values, [1, 5]);
      stop();
    });
  });

  group('untracked in effect', () {
    test('untracked read does not subscribe', () async {
      final a = 1.rx;
      final b = 10.rx;
      var runs = 0;
      effect(() {
        a.value;
        untracked(() => b.value);
        runs++;
      });
      expect(runs, 1);
      b.value = 20;
      await Future<void>.delayed(Duration.zero);
      expect(runs, 1);
      a.value = 2;
      await Future<void>.delayed(Duration.zero);
      expect(runs, 2);
    });
  });
}

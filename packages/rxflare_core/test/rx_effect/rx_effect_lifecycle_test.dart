import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  group('effect lifecycle', () {
    test('an effect whose first run throws does not leak a subscription',
        () async {
      final a = 0.rx;
      var runs = 0;

      expect(
        () => effect(() {
          runs++;
          a.value;
          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );

      a.value = 1;
      await tick();
      expect(runs, 1, reason: 'the caller never got a stop handle, so the '
          'effect must not keep running');
    });

    test('mutating an RxList inside an effect does not re-trigger the effect',
        () async {
      final src = 0.rx;
      final log = RxList<int>([]);
      var runs = 0;
      effect(() {
        runs++;
        if (runs > 10) return; // safety valve so a regression cannot hang
        log.add(src.value);
      });

      src.value = 1;
      await tick();

      expect(runs, 2);
      expect(log.value, [0, 1]);
    });

    test('mutating an RxSet inside an effect does not re-trigger the effect',
        () async {
      final src = 0.rx;
      final seen = RxSet<int>(<int>{});
      var runs = 0;
      effect(() {
        runs++;
        if (runs > 10) return;
        seen.add(src.value);
      });

      src.value = 1;
      await tick();

      expect(runs, 2);
      expect(seen.value, {0, 1});
    });

    test('toggle() inside an effect does not subscribe the effect', () async {
      final trigger = 0.rx;
      final flag = false.rx;
      var runs = 0;
      effect(() {
        runs++;
        if (runs > 10) return;
        trigger.value;
        flag.toggle();
      });

      trigger.value = 1;
      await tick();

      expect(runs, 2);
      expect(flag.value, isFalse);
    });

    test('add() on an RxState<List> inside an effect does not subscribe it',
        () async {
      final src = 0.rx;
      final items = <int>[].rx;
      var runs = 0;
      effect(() {
        runs++;
        if (runs > 10) return;
        items.add(src.value);
      });

      src.value = 1;
      await tick();

      expect(runs, 2);
    });
  });
}

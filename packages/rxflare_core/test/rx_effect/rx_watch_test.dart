import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  group('watch', () {
    test('reads inside the callback do not become dependencies', () async {
      final a = 1.rx;
      final other = 100.rx;
      final seen = <int>[];
      final stop = watch(() => a.value, (v) => seen.add(v + other.value));
      expect(seen, [101]);

      other.value = 200;
      await tick();
      expect(seen, [101], reason: 'only the source expression is tracked');

      a.value = 2;
      await tick();
      expect(seen, [101, 202]);
      stop();
    });

    test('immediate: false skips the initial call', () async {
      final a = 1.rx;
      final seen = <int>[];
      final stop = watch(() => a.value, seen.add, immediate: false);
      expect(seen, isEmpty);
      a.value = 2;
      await tick();
      expect(seen, [2]);
      stop();
    });

    test('distinct: true only fires when the derived value changes', () async {
      final c = 0.rx;
      final seen = <bool>[];
      final stop = watch(() => c.value > 5, seen.add, distinct: true);
      expect(seen, [false]);

      c.value = 1;
      await tick();
      c.value = 2;
      await tick();
      expect(seen, [false], reason: 'still false, no new call');

      c.value = 10;
      await tick();
      expect(seen, [false, true]);
      stop();
    });

    test('without distinct, every dependency change calls the callback',
        () async {
      final c = 0.rx;
      final seen = <bool>[];
      final stop = watch(() => c.value > 5, seen.add);
      c.value = 1;
      await tick();
      expect(seen, [false, false]);
      stop();
    });
  });
}

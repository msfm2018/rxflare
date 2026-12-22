import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('batch', () {
    test('coalesces multiple writes into one notification', () {
      final a = 0.rx;
      final b = 0.rx;
      var notifyCount = 0;

      a.addListener((_) => notifyCount++);
      b.addListener((_) => notifyCount++);

      batch(() {
        a.value = 1;
        b.value = 2;
        a.value = 3;
      });

      expect(a.value, 3);
      expect(b.value, 2);
      // Each state is flushed once at the end of the batch.
      expect(notifyCount, 2);
    });

    test('nested batches flush only at outermost end', () {
      final x = 0.rx;
      var count = 0;
      x.addListener((_) => count++);

      batch(() {
        x.value = 1;
        batch(() {
          x.value = 2;
        });
        x.value = 3;
      });

      expect(x.value, 3);
      expect(count, 1);
    });

    test('reentrant writes during flush are not lost', () {
      final first = 0.rx;
      final second = 0.rx;
      final seen = <String>[];

      first.addListener((_) {
        seen.add('first');
        second.value = 1;
      });
      second.addListener((_) => seen.add('second'));

      batch(() {
        first.value = 1;
      });

      expect(seen, ['first', 'second']);
      expect(second.value, 1);
    });

    test('writes outside batch still notify immediately', () {
      final x = 0.rx;
      var count = 0;
      x.addListener((_) => count++);

      x.value = 1;
      expect(count, 1);
      x.value = 2;
      expect(count, 2);
    });

    test('map field updates do not trigger full-state listeners', () {
      final map = RxMap<String, int>({'a': 1});
      var globalCount = 0;
      var fieldCount = 0;

      map.addListener((_) => globalCount++);
      map.listenByKey('a', (_) => fieldCount++);

      map['a'] = 2;

      expect(map['a'], 2);
      expect(globalCount, 0);
      expect(fieldCount, 2); // initial + field update
    });

    test(
        'list bulk mutation notifies affected fields after the new value is set',
        () {
      final items = RxList<int>([1, 2, 3]);
      var seen = <int>[];

      items.listenByKey(1, (value) => seen.add(value as int));
      items.updateWhere((value) => value > 1, (value) => value + 10);

      expect(items.value, [1, 12, 13]);
      expect(seen, [2, 12]);

      final replaced = RxList<int>([1, 2, 3]);
      var replacedSeen = <int>[];
      replaced.listenByKey(2, (value) => replacedSeen.add(value as int));

      replaced.replaceWhere((value) => value > 1, 99);

      expect(replaced.value, [1, 99, 99]);
      expect(replacedSeen, [3, 99]);
    });
  });

  group('untracked', () {
    test('does not register dependencies while reading', () {
      final a = 1.rx;
      final b = 2.rx;

      final c = computed(() {
        final av = a.value;
        final bv = untracked(() => b.value);
        return av + bv;
      });

      expect(c.value, 3);

      var recomputes = 0;
      c.addListener((_) => recomputes++);

      // Changing b should NOT recompute c (read was untracked).
      b.value = 10;
      expect(recomputes, 0);
      expect(c.value, 3); // stale until a changes, by design of untracked

      // Changing a should recompute and pick up the latest b.
      a.value = 5;
      expect(recomputes, 1);
      expect(c.value, 15);
    });
  });
}

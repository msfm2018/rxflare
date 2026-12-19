import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('RxList collection API coverage', () {
    test('constructor copies the initial list', () {
      final source = [1, 2];
      final list = RxList<int>(source);

      source.add(3);

      expect(list.value, [1, 2]);
      list.dispose();
    });

    test('filtering, searching and predicate helpers return expected values',
        () {
      final list = RxList<int>([1, 2, 3, 4, 2]);

      expect(list.where((value) => value.isEven), [2, 4, 2]);
      expect(list.filter((value) => value > 2), [3, 4]);
      expect(list.maybeFirst((value) => value == 2), 2);
      expect(list.maybeFirst((value) => value == 9), isNull);
      expect(list.find((value) => value == 3), 3);
      expect(list.findIndex((value) => value == 4), 3);
      expect(list.firstWhere((value) => value == 9, orElse: () => -1), -1);
      expect(list.firstWhereOrNull((value) => value == 8), isNull);
      expect(list.singleWhere((value) => value == 3), 3);
      expect(list.indexWhere((value) => value == 3), 2);
      expect(list.contains(4), isTrue);
      expect(list.contains(9), isFalse);
      expect(list.map((value) => 'n$value'), ['n1', 'n2', 'n3', 'n4', 'n2']);
      expect(() => list.find((value) => value == 99), throwsStateError);
      expect(() => list.singleWhere((value) => value == 2), throwsStateError);
      list.dispose();
    });

    test('safeIndex handles valid and invalid indexes', () {
      final list = RxList<String>(['a', 'b']);

      expect(list.safeIndex(0), 'a');
      expect(list.safeIndex(1), 'b');
      expect(list.safeIndex(-1), isNull);
      expect(list.safeIndex(2), isNull);
      list.dispose();
    });

    test('mutation helpers update the list and preserve no-op behavior', () {
      final list = RxList<int>([1, 2, 3]);

      list.add(4);
      expect(list.value, [1, 2, 3, 4]);

      list.addAll([5, 6]);
      expect(list.value, [1, 2, 3, 4, 5, 6]);

      list.insert(1, 10);
      expect(list.value, [1, 10, 2, 3, 4, 5, 6]);

      expect(list.remove(10), isTrue);
      expect(list.remove(99), isFalse);
      expect(list.value, [1, 2, 3, 4, 5, 6]);

      list.removeWhere((value) => value.isEven);
      expect(list.value, [1, 3, 5]);

      list.removeAt(1);
      expect(list.value, [1, 5]);

      expect(list.length, 2);
      expect(list.list, [1, 5]);

      list.clear();
      expect(list.value, isEmpty);
      expect(list.length, 0);
      list.dispose();
    });

    test('structural mutations notify readers of affected indexes', () {
      final list = RxList<int>([10, 20, 30]);
      final seen = <int>[];
      final cancel = list.listenByKey(1, (value) => seen.add(value as int));
      seen.clear();

      list.insert(0, 5);
      expect(seen, [10]);

      seen.clear();
      list.removeAt(0);
      expect(seen, [20]);

      seen.clear();
      list.value = [1, 2, 3];
      expect(seen, isEmpty);

      cancel();
      list.dispose();
    });

    test('append operations notify listeners for newly available indexes', () {
      final list = RxList<int>([10]);
      final seen = <int?>[];
      final cancelOne = list.listenByKey(1, (value) => seen.add(value as int?));
      final cancelTwo = list.listenByKey(2, (value) => seen.add(value as int?));
      seen.clear();

      list.add(20);
      expect(seen, [20]);

      seen.clear();
      list.addAll([30, 40]);
      expect(seen, [30]);

      cancelOne();
      cancelTwo();
      list.dispose();
    });

    test('updateAt avoids notifications for an equal value', () {
      final list = RxList<int>([10, 20]);
      var fieldCalls = 0;
      final cancel = list.listenByKey(0, (_) => fieldCalls++);
      fieldCalls = 0;

      list.updateAt(0, 10);
      expect(fieldCalls, 0);

      list.updateAt(0, 11);
      expect(list.value, [11, 20]);
      expect(fieldCalls, 1);

      cancel();
      list.dispose();
    });

    test('updateAt with global notification preserves global-only semantics', () {
      final list = RxList<int>([10, 20]);
      var fieldCalls = 0;
      var globalCalls = 0;
      final cancelField = list.listenByKey(1, (_) => fieldCalls++);
      final cancelGlobal = list.listen((_) => globalCalls++);
      fieldCalls = 0;
      globalCalls = 0;

      list.updateAt(0, 11, notifyGlobal: true);

      expect(fieldCalls, 0);
      expect(globalCalls, 1);
      cancelField();
      cancelGlobal();
      list.dispose();
    });

    test('bulk update methods do nothing when no element changes', () {
      final list = RxList<int>([1, 2, 3]);
      var calls = 0;
      final cancel = list.listenByKey(1, (_) => calls++);
      calls = 0;

      list.updateWhere((value) => value > 10, (value) => value * 2);
      list.replaceWhere((value) => value > 10, 0);

      expect(list.value, [1, 2, 3]);
      expect(calls, 0);

      cancel();
      list.dispose();
    });

    test('removeWhere evaluates its predicate exactly once per item', () {
      final list = RxList<int>([1, 2, 3, 4]);
      final visited = <int>[];

      list.removeWhere((value) {
        visited.add(value);
        return value.isEven;
      });

      expect(visited, [1, 2, 3, 4]);
      expect(list.value, [1, 3]);
      list.dispose();
    });

    test('mutations after dispose do not report or evaluate changes', () {
      final list = RxList<int>([1, 2]);
      list.dispose();
      var predicateCalls = 0;

      expect(list.remove(1), isFalse);
      list.removeWhere((value) {
        predicateCalls++;
        return true;
      });

      expect(predicateCalls, 0);
      expect(list.value, [1, 2]);
    });

    test('all mutators are inert after dispose', () {
      final list = RxList<int>([1, 2]);
      list.dispose();

      var predicateCalls = 0;
      var updateCalls = 0;
      Iterable<int> generatedItems() sync* {
        predicateCalls++;
        yield 3;
      }

      list[0] = 10;
      list.updateAt(0, 11);
      list.updateWhere((value) {
        predicateCalls++;
        return true;
      }, (value) {
        updateCalls++;
        return value + 1;
      });
      list.replaceWhere((value) {
        predicateCalls++;
        return true;
      }, 0);
      list.add(3);
      list.addAll(generatedItems());
      list.insert(0, 4);
      list.clear();
      list.removeAt(0);

      expect(list.value, [1, 2]);
      expect(predicateCalls, 0);
      expect(updateCalls, 0);
    });

    test('structural mutations do not notify still-out-of-range indexes', () {
      final list = RxList<int>([10, 20, 30]);
      final indexThree = <int?>[];
      final indexFour = <int?>[];
      final cancelThree =
          list.listenByKey(3, (value) => indexThree.add(value as int?));
      final cancelFour =
          list.listenByKey(4, (value) => indexFour.add(value as int?));
      indexThree.clear();
      indexFour.clear();

      list.insert(1, 15);
      expect(indexThree, [30]);
      expect(indexFour, isEmpty);

      indexThree.clear();
      list.removeAt(0);
      expect(indexThree, [null]);
      expect(indexFour, isEmpty);

      cancelThree();
      cancelFour();
      list.dispose();
    });

    test('removeWhere and clear only notify previously valid indexes', () {
      final list = RxList<int>([1, 2, 3, 4]);
      final lastIndexValues = <int?>[];
      final outOfRangeValues = <int?>[];
      final cancelLast =
          list.listenByKey(3, (value) => lastIndexValues.add(value as int?));
      final cancelOutOfRange =
          list.listenByKey(5, (value) => outOfRangeValues.add(value as int?));
      lastIndexValues.clear();
      outOfRangeValues.clear();

      list.removeWhere((value) => value.isEven);
      expect(lastIndexValues, [null]);
      expect(outOfRangeValues, isEmpty);

      final firstIndexValues = <int?>[];
      final cancelFirst =
          list.listenByKey(0, (value) => firstIndexValues.add(value as int?));
      firstIndexValues.clear();
      list.clear();
      expect(firstIndexValues, [null]);
      expect(outOfRangeValues, isEmpty);

      cancelFirst();
      cancelLast();
      cancelOutOfRange();
      list.dispose();
    });

    test('index access throws for out-of-range reads and removals', () {
      final list = RxList<int>([1]);

      expect(() => list[2], throwsRangeError);
      expect(() => list.removeAt(-1), throwsRangeError);
      expect(() => list.removeAt(1), throwsRangeError);
      list.dispose();
    });
  });
}

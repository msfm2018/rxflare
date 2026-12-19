import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> flushEffects() => Future<void>.delayed(Duration.zero);

void main() {
  group('RxMap comprehensive edge cases', () {
    test('adding a key notifies both the whole map and that key', () {
      final map = RxMap<String, int>({'a': 1});
      final globalValues = <Map<String, int>>[];
      final fieldValues = <int?>[];

      map.bind((value) => globalValues.add(Map<String, int>.of(value)));
      map.addFieldListener('b', (dynamic value) {
        fieldValues.add(value as int?);
      });

      map['b'] = 2;

      expect(globalValues, [
        {'a': 1, 'b': 2},
      ]);
      expect(fieldValues, [2]);
    });

    test('removing a key notifies whole-map and removed-key listeners', () {
      final map = RxMap<String, int>({'a': 1, 'b': 2});
      final globalValues = <Map<String, int>>[];
      final removedValues = <int?>[];

      map.bind((value) => globalValues.add(Map<String, int>.of(value)));
      map.addFieldListener('a', (dynamic value) {
        removedValues.add(value as int?);
      });

      expect(map.remove('a'), 1);
      expect(globalValues, [
        {'b': 2},
      ]);
      expect(removedValues, [null]);
    });

    test('clear notifies each removed key exactly once', () {
      final map = RxMap<String, int>({'a': 1, 'b': 2, 'c': 3});
      final globalValues = <Map<String, int>>[];
      final fieldValues = <String, List<int?>>{
        'a': [],
        'b': [],
        'c': [],
      };

      map.bind((value) => globalValues.add(Map<String, int>.of(value)));
      for (final key in fieldValues.keys) {
        map.addFieldListener(key, (dynamic value) {
          fieldValues[key]!.add(value as int?);
        });
      }

      map.clear();

      expect(map.value, isEmpty);
      expect(globalValues, [<String, int>{}]);
      expect(fieldValues, {
        'a': [null],
        'b': [null],
        'c': [null],
      });
    });

    test('clearing an empty map is a no-op', () {
      final map = RxMap<String, int>({});
      var globalCalls = 0;
      var fieldCalls = 0;

      map.bind((_) => globalCalls++);
      map.addFieldListener('a', (_) => fieldCalls++);

      map.clear();

      expect(globalCalls, 0);
      expect(fieldCalls, 0);
    });

    test('batch coalesces repeated field writes and whole-map writes', () {
      final map = RxMap<String, int>({'a': 1});
      final fieldA = <int?>[];
      final fieldB = <int?>[];
      final globalValues = <Map<String, int>>[];

      map.addFieldListener('a', (dynamic value) {
        fieldA.add(value as int?);
      });
      map.addFieldListener('b', (dynamic value) {
        fieldB.add(value as int?);
      });
      map.bind((value) => globalValues.add(Map<String, int>.of(value)));

      batch(() {
        map['a'] = 2;
        map['a'] = 3;
        map['b'] = 4;
        map['b'] = 5;
      });

      expect(fieldA, [3]);
      expect(fieldB, [5]);
      expect(globalValues, [
        {'a': 3, 'b': 5},
      ]);
    });

    test('mutations preserve previously-read map snapshots', () {
      final map = RxMap<String, int>({'a': 1});
      final previous = map.value;

      map['a'] = 2;
      map['b'] = 3;

      expect(previous, {'a': 1});
      expect(map.value, {'a': 2, 'b': 3});
      expect(identical(previous, map.value), isFalse);
    });

    test('field listener failures do not block later field listeners', () {
      final map = RxMap<String, int>({'a': 1});
      final expectedError = StateError('first listener failed');
      var laterListenerCalls = 0;

      map.addFieldListener('a', (_) => throw expectedError);
      map.addFieldListener('a', (_) => laterListenerCalls++);

      expect(() => map['a'] = 2, throwsA(same(expectedError)));
      expect(map.value['a'], 2);
      expect(laterListenerCalls, 1);
    });

    test('containsKey tracks its key and whole-map shape changes', () async {
      final map = RxMap<String, int>({'other': 0});
      final observed = <bool>[];

      final stop = effect(() {
        observed.add(map.containsKey('target'));
      });

      expect(observed, [false]);

      map['other'] = 1;
      await flushEffects();
      expect(observed, [false]);

      map['target'] = 2;
      await flushEffects();
      expect(observed, [false, true]);

      map.remove('target');
      await flushEffects();
      expect(observed, [false, true, false]);

      stop();
    });

    test('reading one key does not react to unrelated key shape changes',
        () async {
      final map = RxMap<String, int>({'a': 1});
      final observed = <int?>[];

      final stop = effect(() {
        observed.add(map['a']);
      });

      expect(observed, [1]);

      map['b'] = 2;
      await flushEffects();
      expect(observed, [1]);

      map.remove('b');
      await flushEffects();
      expect(observed, [1]);

      map['a'] = 3;
      await flushEffects();
      expect(observed, [1, 3]);

      stop();
      map.dispose();
    });

    test('length tracks key additions and removals, not value replacements',
        () async {
      final map = RxMap<String, int>({'a': 1});
      final observed = <int>[];

      final stop = effect(() {
        observed.add(map.length);
      });

      expect(observed, [1]);

      map['a'] = 2;
      await flushEffects();
      expect(observed, [1]);

      map['b'] = 3;
      await flushEffects();
      expect(observed, [1, 2]);

      map.remove('a');
      await flushEffects();
      expect(observed, [1, 2, 1]);

      stop();
    });

    test('disposed map ignores existing-key and new-key writes', () {
      final map = RxMap<String, int>({'a': 1});
      map.dispose();

      map['a'] = 2;
      map['b'] = 3;

      expect(map.isDisposed, isTrue);
      expect(map.value, {'a': 1});
    });

    test('nullable values distinguish a present null from a missing key', () {
      final map = RxMap<String, int?>({'present': null});

      expect(map.containsKey('present'), isTrue);
      expect(map['present'], isNull);
      expect(map.containsKey('missing'), isFalse);
      expect(map.remove('present'), isNull);
      expect(map.containsKey('present'), isFalse);
    });
  });
}

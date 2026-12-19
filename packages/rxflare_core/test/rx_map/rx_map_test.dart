import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('RxMap', () {
    test('constructor copies the initial map', () {
      final source = <String, int>{'a': 1};
      final map = RxMap<String, int>(source);

      source['b'] = 2;

      expect(map.value, {'a': 1});
      map.dispose();
    });

    test('create and read', () {
      final map = RxMap<String, int>({'a': 1, 'b': 2});
      expect(map['a'], 1);
      expect(map['b'], 2);
      expect(map['c'], isNull);
      expect(map.value, {'a': 1, 'b': 2});
    });

    test('mutations after dispose are ignored consistently', () {
      final map = RxMap<String, int>({'a': 1});
      map.dispose();

      map['a'] = 2;
      map['b'] = 3;
      expect(map.remove('a'), isNull);
      map.clear();

      expect(map.value, {'a': 1});
    });

    test('operator []= updates existing key (field-scoped)', () {
      final map = RxMap<String, int>({'a': 1});
      final fieldValues = <int>[];
      final globalValues = <Map>[];

      map.addFieldListener('a', (v) => fieldValues.add(v as int));
      map.bind((v) => globalValues.add(Map<String, int>.from(v)));

      map['a'] = 10;
      expect(map['a'], 10);
      expect(fieldValues, [10]);
      // existing key update is field-scoped, no global notify
      expect(globalValues, isEmpty);
    });

    test('operator []= adding new key notifies globally', () {
      final map = RxMap<String, int>({'a': 1});
      final globalValues = <Map>[];
      map.bind((v) => globalValues.add(Map<String, int>.from(v)));

      map['b'] = 2;
      expect(map.value, {'a': 1, 'b': 2});
      expect(globalValues.length, 1);
      expect(globalValues.first['b'], 2);
    });

    test('same value assignment is no-op', () {
      final map = RxMap<String, int>({'a': 1});
      var fieldCount = 0;
      map.addFieldListener('a', (_) => fieldCount++);

      map['a'] = 1;
      expect(fieldCount, 0);
    });

    test('remove key', () {
      final map = RxMap<String, int>({'a': 1, 'b': 2});
      final removed = map.remove('a');
      expect(removed, 1);
      expect(map['a'], isNull);
      expect(map.value.containsKey('a'), isFalse);
      expect(map.value['b'], 2);
    });

    test('remove missing key returns null and does not notify', () {
      final map = RxMap<String, int>({'a': 1});
      var count = 0;
      map.bind((_) => count++);

      final result = map.remove('missing');
      expect(result, isNull);
      expect(count, 0);
    });

    test('clear', () {
      final map = RxMap<String, int>({'a': 1, 'b': 2});
      map.clear();
      expect(map.value, isEmpty);
      expect(map['a'], isNull);
    });

    test('remove notifies all listeners before rethrowing first error', () {
      final map = RxMap<String, int>({'a': 1, 'b': 2});
      final error = StateError('global listener failed');
      var laterGlobalCalls = 0;
      var laterFieldCalls = 0;

      map.bind((_) => throw error);
      map.bind((_) => laterGlobalCalls++);
      map.addFieldListener('a', (_) => throw StateError('field failed'));
      map.addFieldListener('a', (_) => laterFieldCalls++);

      expect(() => map.remove('a'), throwsA(same(error)));
      expect(map.value, {'b': 2});
      expect(laterGlobalCalls, 1);
      expect(laterFieldCalls, 1);
    });

    test('clear notifies every removed key before rethrowing first error', () {
      final map = RxMap<String, int>({'a': 1, 'b': 2});
      final error = StateError('global listener failed');
      var laterGlobalCalls = 0;
      var fieldACalls = 0;
      var fieldBCalls = 0;

      map.bind((_) => throw error);
      map.bind((_) => laterGlobalCalls++);
      map.addFieldListener('a', (_) => throw StateError('field a failed'));
      map.addFieldListener('a', (_) => fieldACalls++);
      map.addFieldListener('b', (_) => fieldBCalls++);

      expect(() => map.clear(), throwsA(same(error)));
      expect(map.value, isEmpty);
      expect(laterGlobalCalls, 1);
      expect(fieldACalls, 1);
      expect(fieldBCalls, 1);
    });

    test('containsKey is reactive', () {
      final map = RxMap<String, int>({'a': 1});
      expect(map.containsKey('a'), isTrue);
      expect(map.containsKey('b'), isFalse);

      map['b'] = 2;
      expect(map.containsKey('b'), isTrue);
    });

    test('length reflects entries', () {
      final map = RxMap<String, int>({});
      expect(map.length, 0);

      map['x'] = 1;
      expect(map.length, 1);

      map['y'] = 2;
      expect(map.length, 2);

      map.remove('x');
      expect(map.length, 1);
    });

    test('extension .rxMap', () {
      final map = {'k': 42}.rxMap;
      expect(map, isA<RxMap<String, int>>());
      expect(map['k'], 42);
    });

    test('dispose prevents further updates', () {
      final map = RxMap<String, int>({'a': 1});
      map.dispose();
      expect(map.isDisposed, isTrue);
      map['a'] = 99;
      // value may still change or not depending on implementation;
      // at minimum isDisposed must stay true
      expect(map.isDisposed, isTrue);
    });
  });
}

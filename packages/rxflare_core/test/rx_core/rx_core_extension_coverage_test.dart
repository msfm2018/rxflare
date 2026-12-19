import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('Rx core extension coverage', () {
    test('legacy state alias and bool toggle return values', () {
      final state = 1.obs;
      expect(state.value, 1);

      final flag = false.rx;
      expect(flag.toggle(), isTrue);
      expect(flag.value, isTrue);
      expect(flag.toggle(), isFalse);
      expect(flag.value, isFalse);
    });

    test('RxState list helpers read and mutate the wrapped list', () {
      final values = <int>[1, 2].rx;

      expect(values.contains(2), isTrue);
      expect(values.isEmpty, isFalse);
      expect(values.isNotEmpty, isTrue);
      expect(values.length, 2);

      values.add(3);
      expect(values.value, [1, 2, 3]);
      values.remove(2);
      expect(values.value, [1, 3]);
      expect(values.length, 2);

      final empty = <int>[].rx;
      expect(empty.isEmpty, isTrue);
      expect(empty.isNotEmpty, isFalse);
    });

    test('legacy and JSON map extensions create RxMap instances', () {
      final legacy = <String, int>{'a': 1}.obsMap;
      expect(legacy, isA<RxMap<String, int>>());
      expect(legacy['a'], 1);

      final json = <String, dynamic>{'name': 'Ada'}.rxMapD;
      expect(json, isA<RxMap<String, dynamic>>());
      expect(json['name'], 'Ada');

      final legacyJson = <String, dynamic>{'age': 30}.obsMapD;
      expect(legacyJson, isA<RxMap<String, dynamic>>());
      expect(legacyJson['age'], 30);
    });

    test('legacy and specialized list extensions create RxList instances', () {
      final legacy = <int>[1, 2].obsList;
      expect(legacy, isA<RxList<int>>());
      expect(legacy.value, [1, 2]);

      final json = <Map<String, dynamic>>[
        {'id': 1},
      ].rxListMap;
      expect(json, isA<RxList<Map<String, dynamic>>>());
      expect(json.value.single['id'], 1);

      final legacyJson = <Map<String, dynamic>>[
        {'id': 2},
      ].obsListMap;
      expect(legacyJson, isA<RxList<Map<String, dynamic>>>());
      expect(legacyJson.value.single['id'], 2);
    });

    test('legacy Set extension creates RxSet', () {
      final values = <String>{'a', 'b'}.obsSet;
      expect(values, isA<RxSet<String>>());
      expect(values.contains('a'), isTrue);
    });
  });
}

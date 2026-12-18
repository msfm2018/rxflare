import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('RxState.updateField on maps', () {
    test('Map<String, Object> (README example)', () {
      final user = {'name': 'Tom', 'age': 25}.rx;
      final seen = <dynamic>[];
      user.listenByKey('name', seen.add);
      seen.clear();

      user.updateField('name', 'Jerry');

      expect(user.value['name'], 'Jerry');
      expect(user.value['age'], 25);
      expect(seen, ['Jerry']);
    });

    test('Map<String, dynamic>', () {
      final s = <String, dynamic>{'a': 1, 'b': 2}.rx;
      s.updateField('a', 'x');
      expect(s.value, {'a': 'x', 'b': 2});
    });

    test('Map<String, Object?> can be set to null', () {
      final s = <String, Object?>{'a': 1}.rx;
      s.updateField('a', null);
      expect(s.value.containsKey('a'), isTrue);
      expect(s.value['a'], isNull);
    });

    test('Map<String, int> keeps working with a typed copier', () {
      final s = <String, int>{'a': 1, 'b': 2}.rx;
      s.updateField(
        'a',
        10,
        mapCopier: (source) =>
            Map<String, int>.of(source.cast<String, int>()),
      );
      expect(s.value, {'a': 10, 'b': 2});
    });

    test('Map<int, String> keeps working with a typed copier', () {
      final s = <int, String>{1: 'a', 2: 'b'}.rx;
      s.updateField(
        2,
        'z',
        mapCopier: (source) =>
            Map<int, String>.of(source.cast<int, String>()),
      );
      expect(s.value, {1: 'a', 2: 'z'});
    });

    test('typed Map without a compatible copier throws instead of no-op', () {
      final s = <String, int>{'a': 1}.rx;
      expect(
        () => s.updateField('a', 10),
        throwsA(isA<UnsupportedError>()),
      );
      expect(s.value, {'a': 1});
    });

    test('unchanged value does not notify', () {
      final s = {'a': 1}.rx;
      var calls = 0;
      s.listenByKey('a', (_) => calls++);
      calls = 0;
      s.updateField('a', 1);
      expect(calls, 0);
    });
  });

  group('RxState.updateField on lists', () {
    test('updates one index and notifies only that index', () {
      final s = <int>[1, 2, 3].rx;
      var i0 = 0;
      var i1 = 0;
      s.listenByKey(0, (_) => i0++);
      s.listenByKey(1, (_) => i1++);
      i0 = 0;
      i1 = 0;

      s.updateField(1, 20);

      expect(s.value, [1, 20, 3]);
      expect([i0, i1], [0, 1]);
    });

    test('out of range index is ignored', () {
      final s = <int>[1, 2, 3].rx;
      s.updateField(9, 1);
      expect(s.value, [1, 2, 3]);
    });
  });
}

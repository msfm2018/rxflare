import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

class _ExposedState<T> extends RxState<T> {
  _ExposedState(super.value);

  void updateDynamic(dynamic value) => update(value);
  bool updateMany(T value, Iterable<dynamic> fields) =>
      updateFieldsValue(value, fields);
  void updateInternally(T value) => internalUpdate(value);
  void listenWithIdInternally(void Function(dynamic) listener) =>
      addListenerWithId(listener);
}

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  group('RxState round-three edge coverage', () {
    test('getItem handles maps, lists, invalid indices and disposed states', () {
      final map = RxState<Map<String, int>>({'x': 3});
      final list = RxState<List<int>>([4, 5]);
      final scalar = RxState<int>(1);

      expect(map.getItem('x'), 3);
      expect(map.getItem('missing'), isNull);
      expect(list.getItem(1), 5);
      expect(list.getItem(-1), isNull);
      expect(list.getItem(2), isNull);
      expect(list.getItem('1'), isNull);
      expect(scalar.getItem(0), isNull);

      list.dispose();
      expect(list.getItem(0), isNull);
    });

    test('protected update helpers schedule only changed fields', () async {
      final state = _ExposedState<Map<String, int>>({'a': 1, 'b': 2});
      final fieldValues = <dynamic>[];
      var globalCalls = 0;
      state.addFieldListener('a', fieldValues.add);
      state.bind((_) => globalCalls++);

      expect(state.updateMany({'a': 10, 'b': 2}, ['a']), isTrue);
      await _flush();
      expect(fieldValues, [10]);
      expect(globalCalls, 0);

      expect(state.updateMany({'a': 10, 'b': 2}, ['a']), isFalse);
      expect(state.updateMany({'a': 11, 'b': 2}, ['a']), isTrue);
      await _flush();
      expect(fieldValues, [10, 11]);

      state.dispose();
      expect(state.updateMany({'a': 12, 'b': 2}, ['a']), isFalse);
    });

    test('internalUpdate and listener-with-id dispatch work', () async {
      final state = _ExposedState<int>(1);
      final ids = <dynamic>[];
      state.listenWithIdInternally(ids.add);

      state.updateInternally(2);
      await _flush();

      expect(ids, [state.id]);
      state.dispose();
      state.updateInternally(3);
      expect(state.value, 2);
    });

    test('numeric update converts int and double and rejects unsupported types', () {
      final integer = _ExposedState<int>(1);
      final decimal = _ExposedState<double>(1.0);
      final genericNumber = _ExposedState<num>(1);

      integer.updateDynamic(2.8);
      expect(integer.value, 2);

      decimal.updateDynamic(3);
      expect(decimal.value, 3.0);

      genericNumber.updateDynamic(4.5);
      expect(genericNumber.value, 4.5);

      integer.updateDynamic('not a number');
      expect(integer.value, 2);
    });

    test('updateField validates custom map copiers and list indices', () {
      final map = RxState<Map<String, int>>({'a': 1});
      expect(
        () => map.updateField('a', 2, mapCopier: (source) => source),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => map.updateField(
          'a',
          2,
          mapCopier: (source) => <String, Object>{'a': 1},
        ),
        throwsA(isA<UnsupportedError>()),
      );

      final list = RxState<List<int>>([1, 2]);
      list.updateField(5, 9);
      list.updateField(-1, 9);
      list.updateField(0, 1);
      expect(list.value, [1, 2]);
      list.updateField(0, 8);
      expect(list.value, [8, 2]);

      final nullable = RxState<String?>(null);
      nullable.updateField('x', 'ignored');
      expect(nullable.value, isNull);
    });

    test('disposed state ignores async completion and listener registration', () async {
      final state = RxState<int>(1);
      state.dispose();
      var loadingCallbacks = 0;

      await state.runAsyncWithStatus(
        asyncAction: () async => 9,
        onLoading: (_) => loadingCallbacks++,
      );

      state.addListener((_) {});
      state.addFieldListener('x', (_) {});
      state.notifyFieldNow('x');
      state.notifyListenersNow();
      state.value = 7;

      expect(loadingCallbacks, 0);
      expect(state.value, 1);
    });
  });
}

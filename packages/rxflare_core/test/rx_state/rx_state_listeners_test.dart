import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('listener notification safety', () {
    test('a listener that removes an earlier listener is not called twice', () {
      final s = 0.rx;
      var aCalls = 0;
      var bCalls = 0;
      var cCalls = 0;
      late void Function() cancelA;
      cancelA = s.bind((_) => aCalls++);
      s.bind((_) {
        bCalls++;
        cancelA();
      });
      s.bind((_) => cCalls++);

      s.value = 1;

      expect(bCalls, 1, reason: 'each listener must run once per change');
      expect(cCalls, 1);
      expect(aCalls, 0, reason: 'a listener removed before its turn is skipped');
    });

    test('disposing the state from inside a listener does not crash', () {
      final s = 0.rx;
      var lateCalls = 0;
      s.bind((_) => lateCalls++);
      s.bind((_) => s.dispose());

      expect(() => s.value = 1, returnsNormally);
      expect(lateCalls, 0);
    });

    test('a throwing listener does not stop the others, and the error surfaces',
        () {
      final s = 0.rx;
      var other = 0;
      s.bind((_) => other++);
      s.bind((_) => throw StateError('listener failed'));

      expect(() => s.value = 1, throwsA(isA<StateError>()));
      expect(other, 1);
    });

    test('listeners added during a notification wait for the next change', () {
      final s = 0.rx;
      var lateCalls = 0;
      var added = false;
      s.bind((_) {
        if (!added) {
          added = true;
          s.bind((_) => lateCalls++);
        }
      });

      s.value = 1;
      expect(lateCalls, 0);
      s.value = 2;
      expect(lateCalls, 1);
    });
  });

  group('listener registration rollback', () {
    test('listen removes its subscription when the initial callback throws', () {
      final state = 0.rx;
      var calls = 0;

      expect(
        () => state.listen((_) {
          calls++;
          throw StateError('initial listen failed');
        }),
        throwsA(isA<StateError>()),
      );

      expect(calls, 1);
      expect(() => state.value = 1, returnsNormally);
      expect(calls, 1);
      state.dispose();
    });

    test('listenWithId removes its subscription when the initial callback throws',
        () {
      final state = 0.rx;
      var calls = 0;

      expect(
        () => state.listenWithId((_, __) {
          calls++;
          throw StateError('initial listenWithId failed');
        }),
        throwsA(isA<StateError>()),
      );

      expect(calls, 1);
      expect(() => state.value = 1, returnsNormally);
      expect(calls, 1);
      state.dispose();
    });

    test('listenWhere removes its subscription when the initial callback throws',
        () {
      final state = 0.rx;
      var calls = 0;

      expect(
        () => state.listenWhere(
          (_) => true,
          (_) {
            calls++;
            throw StateError('initial listenWhere failed');
          },
        ),
        throwsA(isA<StateError>()),
      );

      expect(calls, 1);
      expect(() => state.value = 1, returnsNormally);
      expect(calls, 1);
      state.dispose();
    });

    test('listenByKey removes its subscription when the initial callback throws',
        () {
      final state = RxState<Map<String, int>>({'count': 0});
      var calls = 0;

      expect(
        () => state.listenByKey('count', (_) {
          calls++;
          throw StateError('initial listenByKey failed');
        }),
        throwsA(isA<StateError>()),
      );

      expect(calls, 1);
      expect(
        () => state.updateField(
          'count',
          1,
          mapCopier: (source) => Map<String, int>.of(source.cast<String, int>()),
        ),
        returnsNormally,
      );
      expect(calls, 1);
      state.dispose();
    });
  });

  group('listenWhere', () {
    test('only emits values that pass the predicate', () {
      final s = 0.rx;
      final seen = <dynamic>[];
      final cancel = s.listenWhere((v) => (v as int) > 5, seen.add);

      s.value = 3;
      s.value = 10;
      s.value = 4;
      s.value = 7;

      expect(seen, [10, 7]);
      cancel();
    });

    test('stops emitting after cancel', () {
      final s = 0.rx;
      final seen = <dynamic>[];
      final cancel = s.listenWhere((v) => true, seen.add);
      cancel();
      s.value = 1;
      expect(seen.contains(1), isFalse);
    });
  });
}

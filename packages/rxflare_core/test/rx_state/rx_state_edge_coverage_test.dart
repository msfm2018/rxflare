import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('RxState listener edge cases', () {
    test('listenWithId emits the current value and state id', () {
      final marker = Object();
      final state = RxState<int>(4, id: marker);
      final values = <int>[];
      final ids = <Object?>[];

      final cancel = state.listenWithId((value, id) {
        values.add(value);
        ids.add(id);
      });

      expect(values, [4]);
      expect(identical(ids.single, marker), isTrue);

      state.value = 8;
      expect(values, [4, 8]);
      expect(identical(ids.last, marker), isTrue);

      cancel();
      state.value = 9;
      expect(values, [4, 8]);
    });

    test('listenByKey emits the initial map value and can be cancelled', () {
      final state = RxState<Map<String, int>>({'a': 1, 'b': 2});
      final values = <dynamic>[];

      final cancel = state.listenByKey('a', values.add);
      expect(values, [1]);

      state.updateField(
        'a',
        10,
        mapCopier: (source) => Map<String, int>.of(source.cast<String, int>()),
      );
      expect(values, [1, 10]);

      cancel();
      state.updateField(
        'a',
        11,
        mapCopier: (source) => Map<String, int>.of(source.cast<String, int>()),
      );
      expect(values, [1, 10]);
    });

    test('field listener errors do not starve other field listeners', () {
      final state = RxState<List<int>>([1, 2]);
      var laterListenerCalled = false;

      state.addFieldListener(0, (_) {
        throw StateError('field listener failed');
      });
      state.addFieldListener(0, (_) {
        laterListenerCalled = true;
      });

      expect(
        () => state.notifyFieldNow(0),
        throwsA(isA<StateError>()),
      );
      expect(laterListenerCalled, isTrue);
    });

    test('updateField falls back to full update for an unknown map key', () {
      final state = RxState<Map<String, int>>({'a': 1});
      var globalNotifications = 0;
      state.bind((_) => globalNotifications++);

      state.updateField('missing', {'replacement': 2});

      expect(state.value, {'replacement': 2});
      expect(globalNotifications, 1);
    });

    test('updateField with an unchanged map field emits nothing', () {
      final state = RxState<Map<String, int>>({'a': 1});
      var fieldNotifications = 0;
      state.addFieldListener('a', (_) => fieldNotifications++);

      state.updateField(
        'a',
        1,
        mapCopier: (source) => Map<String, int>.of(source.cast<String, int>()),
      );

      expect(fieldNotifications, 0);
      expect(state.value, {'a': 1});
    });
  });

  group('RxState asynchronous helpers', () {
    test('runAsyncWithStatus reports loading and updates on success', () async {
      final state = RxState<int>(0);
      final loading = <bool>[];

      await state.runAsyncWithStatus(
        asyncAction: () async => 42,
        onLoading: loading.add,
      );

      expect(loading, [true, false]);
      expect(state.value, 42);
    });

    test('runAsyncWithStatus reports errors and rethrows', () async {
      final state = RxState<int>(0);
      final loading = <bool>[];
      Object? reportedError;

      await expectLater(
        state.runAsyncWithStatus(
          asyncAction: () async => throw StateError('request failed'),
          onLoading: loading.add,
          onError: (error) => reportedError = error,
        ),
        throwsA(isA<StateError>()),
      );

      expect(loading, [true, false]);
      expect(reportedError, isA<StateError>());
      expect(state.value, 0);
    });

    test('runAsync retries and succeeds after a transient failure', () async {
      final state = RxState<int>(0);
      var attempts = 0;
      final loading = <bool>[];

      await state.runAsync(
        retryCount: 1,
        retryDelay: Duration.zero,
        onLoading: loading.add,
        asyncAction: () async {
          attempts++;
          if (attempts == 1) throw StateError('temporary');
          return 7;
        },
      );

      expect(attempts, 2);
      expect(state.value, 7);
      expect(loading, [true, false]);
    });

    test('runAsync with a negative retry count still attempts once', () async {
      final state = RxState<int>(0);
      var attempts = 0;

      await expectLater(
        state.runAsync(
          retryCount: -1,
          retryDelay: Duration.zero,
          asyncAction: () async {
            attempts++;
            throw StateError('failed');
          },
        ),
        throwsA(isA<StateError>()),
      );

      expect(attempts, 1);
    });
  });
}

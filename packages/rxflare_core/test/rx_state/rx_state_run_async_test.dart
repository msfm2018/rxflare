import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('runAsync', () {
    test('stores the result and reports loading', () async {
      final s = 0.rx;
      final loading = <bool>[];
      await s.runAsync(
        asyncAction: () async => 42,
        onLoading: loading.add,
      );
      expect(s.value, 42);
      expect(loading, [true, false]);
    });

    test('retries then succeeds', () async {
      final s = 0.rx;
      var attempts = 0;
      await s.runAsync(
        asyncAction: () async {
          attempts++;
          if (attempts < 3) throw StateError('flaky');
          return 7;
        },
        retryCount: 3,
        retryDelay: Duration.zero,
      );
      expect(attempts, 3);
      expect(s.value, 7);
    });

    test('gives up after retryCount retries and rethrows the real error',
        () async {
      final s = 0.rx;
      var attempts = 0;
      Object? error;
      try {
        await s.runAsync(
          asyncAction: () async {
            attempts++;
            throw StateError('always');
          },
          retryCount: 2,
          retryDelay: Duration.zero,
        );
      } catch (e) {
        error = e;
      }
      expect(attempts, 3);
      expect(error, isA<StateError>());
    });

    test('a negative retryCount behaves like 0 instead of crashing', () async {
      final s = 0.rx;
      var attempts = 0;
      Object? error;
      try {
        await s.runAsync(
          asyncAction: () async {
            attempts++;
            throw StateError('once');
          },
          retryCount: -1,
          retryDelay: Duration.zero,
        );
      } catch (e) {
        error = e;
      }
      expect(attempts, 1);
      expect(error, isA<StateError>());
    });

    test('onLoading false runs when the initial loading callback throws', () async {
      final s = 0.rx;
      var actionCalled = false;
      final loading = <bool>[];

      await expectLater(
        s.runAsyncWithStatus(
          asyncAction: () async {
            actionCalled = true;
            return 1;
          },
          onLoading: (value) {
            loading.add(value);
            if (value) throw StateError('loading callback');
          },
        ),
        throwsA(isA<StateError>()),
      );

      expect(actionCalled, isFalse);
      expect(loading, [true, false]);
      expect(s.value, 0);
    });

    test('onError callback failure does not replace the action error', () async {
      final s = 0.rx;
      final actionError = StateError('action failed');

      await expectLater(
        s.runAsyncWithStatus(
          asyncAction: () async => throw actionError,
          onError: (_) => throw ArgumentError('error callback failed'),
        ),
        throwsA(same(actionError)),
      );
    });

    test('onLoading false failure does not replace the action error', () async {
      final s = 0.rx;
      final actionError = StateError('action failed');

      await expectLater(
        s.runAsyncWithStatus(
          asyncAction: () async => throw actionError,
          onLoading: (value) {
            if (!value) throw ArgumentError('finish callback failed');
          },
        ),
        throwsA(same(actionError)),
      );
    });
  });
}

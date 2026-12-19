import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('RxFuture configuration validation', () {
    test('rejects non-positive maxConcurrentRequests', () {
      expect(
        () => RxFuture<int>(
          (_) async => 1,
          maxConcurrentRequests: 0,
          skipInitialRequest: true,
        ),
        throwsArgumentError,
      );
      expect(
        () => RxFuture<int>(
          (_) async => 1,
          maxConcurrentRequests: -1,
          skipInitialRequest: true,
        ),
        throwsArgumentError,
      );
    });

    test('rejects non-positive pollInterval', () {
      expect(
        () => RxFuture<int>(
          (_) async => 1,
          pollInterval: Duration.zero,
          skipInitialRequest: true,
        ),
        throwsArgumentError,
      );
      expect(
        () => RxFuture<int>(
          (_) async => 1,
          pollInterval: const Duration(microseconds: -1),
          skipInitialRequest: true,
        ),
        throwsArgumentError,
      );
    });
  });

  group('RxFuture advanced state and cache behavior', () {
    test('keeps previous data while refreshing and after a soft error',
        () async {
      final first = Completer<int>();
      final second = Completer<int>();
      var calls = 0;
      final future = RxFuture<int>(
        (_) => ++calls == 1 ? first.future : second.future,
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      await _flush();
      first.complete(10);
      await _flush();
      expect(future.data, 10);

      future.refresh(force: true);
      await _flush();
      expect(future.isStale, isTrue);
      expect(future.data, 10);

      second.completeError(StateError('refresh failed'));
      await _flush();

      expect(future.hasData, isTrue);
      expect(future.data, 10);
      expect(future.hasError, isFalse);
      expect(future.hasSoftError, isTrue);
      expect(future.lastSoftError, isA<StateError>());
      future.dispose();
    });

    test('retries a failed request and publishes the successful result',
        () async {
      var calls = 0;
      final future = RxFuture<int>(
        (_) async {
          calls++;
          if (calls == 1) throw StateError('temporary failure');
          return 42;
        },
        maxRetries: 1,
        retryDelay: Duration.zero,
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(calls, 2);
      expect(future.data, 42);
      expect(future.hasError, isFalse);
      future.dispose();
    });

    test('cancellation during retry backoff prevents another loader call',
        () async {
      var calls = 0;
      CancelToken? token;
      final future = RxFuture<int>(
        (value) async {
          calls++;
          token = value;
          if (calls == 1) throw StateError('temporary failure');
          return 42;
        },
        maxRetries: 2,
        retryDelay: const Duration(milliseconds: 60),
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      await _flush();
      expect(calls, 1);
      expect(future.isRequesting, isTrue);

      future.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 90));
      await _flush();

      expect(token!.isCanceled, isTrue);
      expect(calls, 1,
          reason: 'a canceled retry must not call the loader again');
      expect(future.isRequesting, isFalse);
      future.dispose();
    });

    test('uses a fresh cache without issuing another request', () async {
      var calls = 0;
      final future = RxFuture<int>(
        (_) async => ++calls,
        enableCache: true,
        staleTime: const Duration(hours: 1),
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      await _flush();
      expect(future.data, 1);
      expect(future.cacheTime, isNotNull);

      future.refresh();
      await _flush();

      expect(calls, 1);
      expect(future.data, 1);
      future.dispose();
    });

    test('reset clears snapshot, cache, and soft error state', () async {
      final future = RxFuture<int>(
        (_) async => 7,
        enableCache: true,
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      await _flush();
      expect(future.hasData, isTrue);
      expect(future.cacheTime, isNotNull);

      future.reset();

      expect(future.value.connectionState, ConnectionState.none);
      expect(future.hasData, isFalse);
      expect(future.cacheTime, isNull);
      expect(future.hasSoftError, isFalse);
      expect(future.isRefreshing, isFalse);
      expect(future.isRetrying, isFalse);
      expect(future.isPolling, isFalse);
      future.dispose();
    });

    test('listenState emits when the async snapshot changes', () async {
      var notifications = 0;
      final future = RxFuture<int>(
        (_) async => 3,
        skipInitialRequest: true,
      );
      future.listenState(() => notifications++);

      future.refresh(force: true);
      await _flush();

      expect(notifications, greaterThan(0));
      expect(future.data, 3);
      future.dispose();
    });
    test('a throwing loading listener does not leak the request slot',
        () async {
      var hasThrown = false;
      final future = RxFuture<int>(
        (_) async => 42,
        skipInitialRequest: true,
      );

      future.bind((snapshot) {
        if (!hasThrown && snapshot.connectionState == ConnectionState.waiting) {
          hasThrown = true;
          throw StateError('loading listener failed');
        }
      });

      future.refresh(force: true);
      await _flush();

      expect(hasThrown, isTrue);
      expect(future.isRequesting, isFalse,
          reason: 'a listener exception must not retain a concurrency slot');
      expect(future.hasError, isTrue);
      expect(future.error, isA<StateError>());
      future.dispose();
    });
    test('a throwing global error handler does not block the error snapshot',
        () async {
      final previousHandler = RxFuture.globalOnError;
      final previousFlutterHandler = FlutterError.onError;
      FlutterErrorDetails? reportedHandlerError;
      RxFuture.globalOnError = (_, __) {
        throw StateError('global error handler failed');
      };
      FlutterError.onError = (details) {
        reportedHandlerError = details;
      };

      try {
        final future = RxFuture<int>(
          (_) async => throw StateError('loader failed'),
          skipInitialRequest: true,
        );

        future.refresh(force: true);
        await _flush();

        expect(future.hasError, isTrue);
        expect(future.error, isA<StateError>());
        expect(future.isLoading, isFalse);
        expect(future.isRequesting, isFalse);
        expect(reportedHandlerError?.exception, isA<StateError>());
        expect(reportedHandlerError?.library, 'rxflare_core');
        future.dispose();
      } finally {
        RxFuture.globalOnError = previousHandler;
        FlutterError.onError = previousFlutterHandler;
      }
    });

    test('throwing cancel hooks do not block queued refresh or dispose',
        () async {
      final first = Completer<int>();
      final second = Completer<int>();
      final previousFlutterHandler = FlutterError.onError;
      final reportedErrors = <FlutterErrorDetails>[];
      FlutterError.onError = reportedErrors.add;

      var calls = 0;
      CancelToken? firstToken;
      CancelToken? secondToken;
      final future = RxFuture<int>(
        (token) {
          calls++;
          if (calls == 1) {
            firstToken = token;
            token!.onCancel = () => throw StateError('cancel hook failed');
            return first.future;
          }
          secondToken = token;
          token!.onCancel = () => throw StateError('dispose hook failed');
          return second.future;
        },
        skipInitialRequest: true,
      );

      try {
        future.refresh(force: true);
        await _flush();
        expect(calls, 1);

        future.refresh(force: true);
        await _flush();
        expect(firstToken!.isCanceled, isTrue);
        expect(calls, 1);
        expect(reportedErrors, hasLength(1));

        first.complete(1);
        await _flush();
        expect(calls, 2);

        // Leave the second loader active so dispose() must cancel its token.
        future.dispose();
        expect(future.isDisposed, isTrue);
        expect(secondToken!.isCanceled, isTrue);
        expect(reportedErrors, hasLength(2));

        second.complete(2);
        await _flush();
      } finally {
        FlutterError.onError = previousFlutterHandler;
        future.dispose();
      }
    });

    test('throttled refresh and retry do not leave activity flags set',
        () async {
      var calls = 0;
      final future = RxFuture<int>(
        (_) async => ++calls,
        throttle: const Duration(seconds: 1),
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      await _flush();
      expect(calls, 1);
      expect(future.isRefreshing, isFalse);

      future.refresh(force: true);
      await _flush();
      expect(calls, 1);
      expect(future.isRefreshing, isFalse);

      future.retry();
      await _flush();
      expect(calls, 1);
      expect(future.isRetrying, isFalse);
      expect(future.isPolling, isFalse);
      future.dispose();
    });

    test('cancel stops a pending debounced retry', () async {
      var calls = 0;
      final future = RxFuture<int>(
        (_) async {
          calls++;
          return 42;
        },
        debounce: const Duration(milliseconds: 40),
        skipInitialRequest: true,
      );

      future.retry();
      expect(future.isRetrying, isTrue);
      future.cancel();
      expect(future.isRetrying, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 60));
      await _flush();

      expect(calls, 0,
          reason: 'cancel must prevent a debounced request from starting');
      expect(future.isRequesting, isFalse);
      future.dispose();
    });
  });
    test('cancel clears the throttle window so refresh can restart immediately',
        () async {
      final first = Completer<int>();
      var calls = 0;
      final future = RxFuture<int>(
        (_) {
          calls++;
          if (calls == 1) return first.future;
          return Future<int>.value(2);
        },
        throttle: const Duration(seconds: 5),
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      await _flush();
      expect(calls, 1);
      expect(future.isRequesting, isTrue);

      future.cancel();
      expect(future.isRequesting, isTrue,
          reason: 'the canceled loader still owns its slot until completion');

      first.complete(1);
      await _flush();
      expect(future.isRequesting, isFalse);

      future.refresh(force: true);
      await _flush();

      expect(calls, 2,
          reason: 'cancel should reset the throttle window for a new refresh');
      expect(future.data, 2);
      future.dispose();
    });

}

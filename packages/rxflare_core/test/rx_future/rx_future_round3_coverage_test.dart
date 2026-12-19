import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('RxFuture round-three request coverage', () {
    test('skipInitialRequest waits for a dependency change', () async {
      final dependency = RxState<int>(0);
      var calls = 0;
      final future = RxFuture<int>(
        (_) async => ++calls,
        dependencies: [dependency],
        skipInitialRequest: true,
      );

      await _flush();
      expect(calls, 0);
      expect(future.hasData, isFalse);

      dependency.value = 1;
      await _flush();
      expect(calls, 1);
      expect(future.data, 1);

      future.dispose();
      dependency.value = 2;
      await _flush();
      expect(calls, 1);
      dependency.dispose();
    });

    test('dependencies do not duplicate the constructor initial request', () async {
      final dependency = RxState<int>(0);
      var calls = 0;
      final future = RxFuture<int>(
        (_) async => ++calls,
        dependencies: [dependency],
      );

      await _flush();
      expect(calls, 1);
      expect(future.data, 1);

      dependency.value = 1;
      await _flush();
      expect(calls, 2);
      expect(future.data, 2);

      future.dispose();
      dependency.dispose();
    });

    test('non-forced refresh while requesting is ignored', () async {
      final request = Completer<int>();
      var calls = 0;
      final future = RxFuture<int>(
        (_) {
          calls++;
          return request.future;
        },
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      await _flush();
      expect(future.isRequesting, isTrue);

      future.refresh();
      await _flush();
      expect(calls, 1);

      request.complete(7);
      await _flush();
      expect(future.data, 7);
      future.dispose();
    });

    test('failed request reports global error and retry clears it on success', () async {
      final oldHandler = RxFuture.globalOnError;
      final errors = <Object>[];
      RxFuture.globalOnError = (error, stack) => errors.add(error);
      var calls = 0;
      final future = RxFuture<int>(
        (_) async {
          calls++;
          if (calls == 1) throw StateError('offline');
          return 12;
        },
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      await _flush();
      expect(future.hasError, isTrue);
      expect(errors, hasLength(1));

      future.retry();
      await _flush();
      expect(future.data, 12);
      expect(future.hasSoftError, isFalse);
      expect(future.isRetrying, isFalse);

      future.dispose();
      RxFuture.globalOnError = oldHandler;
    });

    test('throttle suppresses an immediate second request', () async {
      var calls = 0;
      final future = RxFuture<int>(
        (_) async => ++calls,
        throttle: const Duration(milliseconds: 80),
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      await _flush();
      expect(future.data, 1);

      future.refresh(force: true);
      await _flush();
      expect(calls, 1);

      await Future<void>.delayed(const Duration(milliseconds: 100));
      future.refresh(force: true);
      await _flush();
      expect(calls, 2);
      expect(future.data, 2);
      future.dispose();
    });

    test('debounce coalesces rapid refresh calls and dispose cancels timer', () async {
      var calls = 0;
      final future = RxFuture<int>(
        (_) async => ++calls,
        debounce: const Duration(milliseconds: 40),
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      future.refresh(force: true);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await _flush();
      expect(calls, 1);

      future.refresh(force: true);
      future.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(calls, 1);
    });

    test('reset clears active flags and CancelToken callback is one-shot', () async {
      final request = Completer<int>();
      CancelToken? token;
      final future = RxFuture<int>(
        (value) {
          token = value;
          return request.future;
        },
        skipInitialRequest: true,
      );

      future.refresh(force: true);
      await _flush();
      var cancellations = 0;
      token!.onCancel = () => cancellations++;

      future.reset();
      future.reset();
      expect(token!.isCanceled, isTrue);
      expect(cancellations, 1);
      expect(future.value.connectionState, ConnectionState.none);
      expect(future.isRefreshing, isFalse);
      expect(future.isRetrying, isFalse);
      expect(future.isPolling, isFalse);

      request.complete(1);
      await _flush();
      future.dispose();
    });
  });
}

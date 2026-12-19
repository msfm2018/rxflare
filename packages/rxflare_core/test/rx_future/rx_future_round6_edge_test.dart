import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('RxFuture remaining edge coverage', () {
    test('loading, initial loading and error getters reflect snapshots', () async {
      final pending = Completer<int>();
      final future = RxFuture<int>(
        (_) => pending.future,
        skipInitialRequest: true,
      );

      expect(future.hasData, isFalse);
      expect(future.hasError, isFalse);
      expect(future.data, isNull);
      expect(future.error, isNull);
      expect(future.isLoading, isFalse);
      expect(future.isInitialLoading, isFalse);

      future.refresh(force: true);
      await _flush();
      expect(future.isLoading, isTrue);
      expect(future.isInitialLoading, isTrue);

      pending.complete(42);
      await _flush();
      expect(future.hasData, isTrue);
      expect(future.data, 42);
      expect(future.error, isNull);
      expect(future.isLoading, isFalse);
      expect(future.isInitialLoading, isFalse);
      future.dispose();

      final failed = RxFuture<int>(
        (_) async => throw StateError('getter error'),
        skipInitialRequest: true,
      );
      failed.refresh(force: true);
      await _flush();
      expect(failed.hasError, isTrue);
      expect(failed.error, isA<StateError>());
      expect(failed.isInitialLoading, isFalse);
      failed.dispose();
    });

    test('polling skips overlapping requests and starts the next poll', () async {
      final requests = <Completer<int>>[];
      final future = RxFuture<int>(
        (_) {
          final request = Completer<int>();
          requests.add(request);
          return request.future;
        },
        pollInterval: const Duration(milliseconds: 12),
      );

      await _flush();
      expect(requests, hasLength(1));
      expect(future.isRequesting, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(requests, hasLength(1), reason: 'polling must skip an active request');

      requests[0].complete(1);
      await _flush();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await _flush();

      expect(requests, hasLength(2));
      expect(future.isPolling, isTrue);
      requests[1].complete(2);
      await _flush();
      expect(future.data, 2);
      expect(future.isPolling, isFalse);
      future.dispose();
    });
  });
}

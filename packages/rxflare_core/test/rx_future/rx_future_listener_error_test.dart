import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('RxFuture listener error isolation', () {
    test('a throwing success listener does not turn success into a soft error',
        () async {
      final future = RxFuture<int>(
        (_) async => 42,
        skipInitialRequest: true,
      );
      var thrown = false;
      final previousFlutterHandler = FlutterError.onError;
      FlutterErrorDetails? reportedError;
      FlutterError.onError = (details) {
        reportedError = details;
      };

      try {
        future.bind((snapshot) {
          if (!thrown &&
              snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData) {
            thrown = true;
            throw StateError('success listener failed');
          }
        });

        future.refresh(force: true);
        await _flush();

        expect(thrown, isTrue);
        expect(future.hasData, isTrue);
        expect(future.data, 42);
        expect(future.hasError, isFalse);
        expect(future.hasSoftError, isFalse,
            reason: 'listener failures are not loader failures');
        expect(future.isRequesting, isFalse);
        expect(reportedError?.exception, isA<StateError>());
        expect(reportedError?.library, 'rxflare_core');
      } finally {
        future.dispose();
        FlutterError.onError = previousFlutterHandler;
      }
    });

    test('a throwing error listener is reported without escaping the request',
        () async {
      final future = RxFuture<int>(
        (_) async => throw StateError('loader failed'),
        skipInitialRequest: true,
      );
      var thrown = false;
      final previousFlutterHandler = FlutterError.onError;
      FlutterErrorDetails? reportedError;
      FlutterError.onError = (details) {
        reportedError = details;
      };

      try {
        future.bind((snapshot) {
          if (!thrown &&
              snapshot.connectionState == ConnectionState.done &&
              snapshot.hasError) {
            thrown = true;
            throw StateError('error listener failed');
          }
        });

        future.refresh(force: true);
        await _flush();

        expect(thrown, isTrue);
        expect(future.hasError, isTrue);
        expect(future.error, isA<StateError>());
        expect(future.isRequesting, isFalse);
        expect(reportedError?.exception, isA<StateError>());
        expect(reportedError?.library, 'rxflare_core');
      } finally {
        future.dispose();
        FlutterError.onError = previousFlutterHandler;
      }
    });

    test('a throwing cache listener does not suppress stale revalidation',
        () async {
      var calls = 0;
      final future = RxFuture<int>(
        (_) async => ++calls,
        enableCache: true,
        staleTime: Duration.zero,
        skipInitialRequest: true,
      );
      final previousFlutterHandler = FlutterError.onError;
      FlutterErrorDetails? reportedError;
      FlutterError.onError = (details) {
        reportedError = details;
      };

      try {
        future.refresh(force: true);
        await _flush();
        expect(future.data, 1);

        // Keep the cache while making the visible snapshot differ, so cache
        // restoration notifies the listener below.
        future.value = const AsyncSnapshot.nothing();
        var thrown = false;
        future.bind((snapshot) {
          if (!thrown &&
              snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData) {
            thrown = true;
            throw StateError('cache listener failed');
          }
        });

        future.refresh();
        await _flush();

        expect(thrown, isTrue);
        expect(calls, 2,
            reason: 'stale cache must still trigger network revalidation');
        expect(future.data, 2);
        expect(future.hasSoftError, isFalse);
        expect(reportedError?.exception, isA<StateError>());
      } finally {
        future.dispose();
        FlutterError.onError = previousFlutterHandler;
      }
    });
  });
}

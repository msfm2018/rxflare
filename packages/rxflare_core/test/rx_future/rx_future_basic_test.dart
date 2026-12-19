import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('RxFuture basic', () {
    test('successful load sets AsyncSnapshot with data', () async {
      final future = RxFuture<int>(
        (token) async {
          await Future.delayed(const Duration(milliseconds: 10));
          return 42;
        },
        skipInitialRequest: true,
      );

      expect(future.value.connectionState, ConnectionState.none);

      future.refresh(force: true);
      await Future.delayed(const Duration(milliseconds: 80));

      expect(future.value.hasData, isTrue);
      expect(future.value.data, 42);
      expect(future.value.hasError, isFalse);
    });

    test('error load sets AsyncSnapshot with error', () async {
      final future = RxFuture<int>(
        (token) async {
          await Future.delayed(const Duration(milliseconds: 5));
          throw Exception('network fail');
        },
        skipInitialRequest: true,
        maxRetries: 0,
      );

      future.refresh(force: true);
      await Future.delayed(const Duration(milliseconds: 60));

      expect(future.value.hasError, isTrue);
      expect(future.value.error, isA<Exception>());
    });

    test('factory RxFuture.search creates instance', () {
      final f = RxFuture<String>.search((token) async => 'ok');
      expect(f, isA<RxFuture<String>>());
      expect(f.debounce, isNotNull);
    });

    test('factory RxFuture.poll creates instance', () {
     
      final f = RxFuture<int>.poll(
  (token) async => 1,
  interval: const Duration(seconds: 1),
);
      expect(f, isA<RxFuture<int>>());
      expect(f.pollInterval, const Duration(seconds: 1));
      f.dispose();
    });

    test('dispose marks disposed', () {
      final f = RxFuture<int>(
        (token) async => 1,
        skipInitialRequest: true,
      );
      f.dispose();
      expect(f.isDisposed, isTrue);
    });
  });
}

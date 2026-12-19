import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> flushAsync() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('RxFuture request race conditions', () {
    test('a cancelled older request cannot overwrite a newer result', () async {
      final first = Completer<int>();
      final second = Completer<int>();
      CancelToken? firstToken;
      var calls = 0;

      final future = RxFuture<int>(
        (token) {
          calls++;
          if (calls == 1) {
            firstToken = token;
            return first.future;
          }
          return second.future;
        },
        skipInitialRequest: true,
        maxConcurrentRequests: 2,
      );

      future.refresh(force: true);
      await flushAsync();
      expect(calls, 1);

      future.refresh(force: true);
      await flushAsync();

      expect(calls, 2);
      expect(firstToken?.isCanceled, isTrue);

      second.complete(2);
      await flushAsync();
      expect(future.data, 2);

      first.complete(1);
      await flushAsync();

      expect(future.data, 2);
      expect(future.hasError, isFalse);
      future.dispose();
    });

    test('cancel marks the active token and ignores its late result', () async {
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
      await flushAsync();
      expect(future.isRequesting, isTrue);

      future.cancel();
      expect(token?.isCanceled, isTrue);

      request.complete(7);
      await flushAsync();

      expect(future.hasData, isFalse);
      expect(future.isDisposed, isFalse);
      future.dispose();
    });
  });
}

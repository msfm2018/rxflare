import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  test('force refresh is queued until a non-cooperative request releases its slot',
      () async {
    final first = Completer<int>();
    final second = Completer<int>();
    CancelToken? firstToken;
    var calls = 0;

    final future = RxFuture<int>(
      (token) {
        calls++;
        if (calls == 1) {
          firstToken = token;
          return first.future; // Deliberately ignores cancellation.
        }
        return second.future;
      },
      skipInitialRequest: true,
    );

    future.refresh(force: true);
    await _flush();
    expect(calls, 1);
    expect(future.isRequesting, isTrue);

    future.refresh(force: true);
    await _flush();

    expect(firstToken?.isCanceled, isTrue);
    expect(calls, 1, reason: 'the configured concurrency limit is one');
    expect(future.isRequesting, isTrue,
        reason: 'the cancelled loader still occupies its request slot');

    first.complete(1);
    await _flush();

    expect(calls, 2, reason: 'the pending refresh must start when the slot frees');
    expect(future.isRequesting, isTrue);

    second.complete(2);
    await _flush();

    expect(future.data, 2);
    expect(future.isRequesting, isFalse);
    future.dispose();
  });

  test('cancel also clears a refresh waiting for an available slot', () async {
    final first = Completer<int>();
    var calls = 0;
    final future = RxFuture<int>(
      (_) {
        calls++;
        return first.future;
      },
      skipInitialRequest: true,
    );

    future.refresh(force: true);
    await _flush();
    future.refresh(force: true);
    await _flush();
    future.cancel();

    first.complete(1);
    await _flush();

    expect(calls, 1);
    expect(future.data, isNull);
    future.dispose();
  });
}

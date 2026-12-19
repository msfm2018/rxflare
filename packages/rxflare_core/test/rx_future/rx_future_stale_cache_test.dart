import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  test('stale cache is served while exactly one revalidation starts', () async {
    final revalidation = Completer<int>();
    var requests = 0;

    final future = RxFuture<int>(
      (_) {
        requests++;
        if (requests == 1) return Future<int>.value(1);
        return revalidation.future;
      },
      enableCache: true,
      cacheMaxAge: const Duration(minutes: 1),
      staleTime: Duration.zero,
    );

    await _flush();
    expect(future.data, 1);
    expect(requests, 1);

    // The cached value is still within cacheMaxAge, but is stale. A normal
    // refresh should serve that value and start one background revalidation.
    future.refresh();
    await _flush();

    expect(requests, 2);
    expect(future.data, 1);
    expect(future.isRequesting, isTrue);

    revalidation.complete(2);
    await _flush();

    expect(future.data, 2);
    expect(future.isRequesting, isFalse);
    future.dispose();
  });
  test('null is a valid cached result for nullable futures', () async {
    var requests = 0;
    final future = RxFuture<String?>(
      (_) async {
        requests++;
        return null;
      },
      enableCache: true,
      cacheMaxAge: const Duration(minutes: 1),
      staleTime: const Duration(minutes: 1),
    );

    await _flush();
    expect(requests, 1);
    expect(future.cacheTime, isNotNull);

    future.refresh();
    await _flush();

    expect(requests, 1,
        reason: 'a cached null must be treated as a cache hit');
    expect(future.cacheTime, isNotNull);
    expect(future.isRequesting, isFalse);
    future.dispose();
  });
}

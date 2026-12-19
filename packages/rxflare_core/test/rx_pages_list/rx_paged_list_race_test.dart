import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> flushAsync() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('RxPagedList request races', () {
    test('concurrent requests for the same page share one loader call',
        () async {
      final result = Completer<PageResult<int>>();
      var calls = 0;

      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        autoLoadFirstPage: false,
        loader: (page, size) {
          calls++;
          return result.future;
        },
      );

      final first = list.ensureLoaded(0);
      final second = list.ensureLoaded(1);
      await flushAsync();

      expect(calls, 1);

      result.complete(const PageResult<int>([10, 20], totalCount: 2));
      await Future.wait([first, second]);

      expect(list.peek(0), 10);
      expect(list.peek(1), 20);
      list.dispose();
    });

    test('invalidate discards the result of an older in-flight request',
        () async {
      final oldResult = Completer<PageResult<int>>();
      final newResult = Completer<PageResult<int>>();
      var calls = 0;

      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        autoLoadFirstPage: false,
        loader: (page, size) {
          calls++;
          return calls == 1 ? oldResult.future : newResult.future;
        },
      );

      final oldRequest = list.ensureLoaded(0);
      await flushAsync();
      expect(calls, 1);

      final refreshRequest = list.invalidate();
      await flushAsync();
      expect(calls, 2);

      newResult.complete(const PageResult<int>([100, 200], totalCount: 2));
      await refreshRequest;
      expect(list.peek(0), 100);

      oldResult.complete(const PageResult<int>([1, 2], totalCount: 2));
      await oldRequest;
      await flushAsync();

      expect(list.peek(0), 100);
      expect(list.peek(1), 200);
      list.dispose();
    });
  });
}

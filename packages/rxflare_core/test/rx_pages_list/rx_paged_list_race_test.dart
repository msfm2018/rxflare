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

    test('ensureLoaded force intent is retained for an already queued page',
        () async {
      final requested = <int>[];
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        initialTotalCount: 200,
        autoLoadFirstPage: false,
        loader: (page, size) async {
          requested.add(page);
          return PageResult<int>(
            [page * size, page * size + 1],
            totalCount: 200,
          );
        },
      );
      list.addFieldListener(100, (_) {});

      // This queues page 0 as a non-forced read. The far-away watcher makes
      // that queued request eligible for dropping unless ensureLoaded upgrades it.
      expect(list[0], isNull);
      final loaded = list.ensureLoaded(0);
      await loaded.timeout(const Duration(seconds: 2));

      expect(requested, [0]);
      expect(list.peek(0), 0);
      list.dispose();
    });

    test('invalidate keeps old loaders inside the concurrency limit',
        () async {
      final oldResult = Completer<PageResult<int>>();
      final newResult = Completer<PageResult<int>>();
      var calls = 0;
      var active = 0;
      var maxActive = 0;

      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        maxConcurrent: 1,
        autoLoadFirstPage: false,
        loader: (page, size) async {
          calls++;
          active++;
          if (active > maxActive) maxActive = active;
          try {
            return await (calls == 1 ? oldResult.future : newResult.future);
          } finally {
            active--;
          }
        },
      );

      final oldRequest = list.ensureLoaded(0);
      await flushAsync();
      expect(calls, 1);
      expect(active, 1);

      final refreshRequest = list.invalidate();
      await flushAsync();

      // The invalidated loader is still running, so the new generation must
      // wait instead of exceeding maxConcurrent.
      expect(calls, 1);
      expect(active, 1);
      expect(maxActive, 1);

      oldResult.complete(const PageResult<int>([1, 2], totalCount: 2));
      await oldRequest;
      await flushAsync();

      expect(calls, 2);
      expect(active, 1);
      expect(maxActive, 1);

      newResult.complete(const PageResult<int>([100, 200], totalCount: 2));
      await refreshRequest;

      expect(active, 0);
      expect(maxActive, 1);
      expect(list.peek(0), 100);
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

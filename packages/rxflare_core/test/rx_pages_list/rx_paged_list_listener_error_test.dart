import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> flushAsync() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('RxPagedList listener error handling', () {
    test('field listener errors do not strand waiters or queued pages',
        () async {
      final requested = <int>[];
      final pageResults = <int, Completer<PageResult<int>>>{};
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        maxConcurrent: 1,
        initialTotalCount: 4,
        autoLoadFirstPage: false,
        loader: (page, size) {
          requested.add(page);
          final result = Completer<PageResult<int>>();
          pageResults[page] = result;
          return result.future;
        },
      );
      var laterFieldNotifications = 0;
      list.addFieldListener(0, (_) {
        throw StateError('row listener failed');
      });
      list.addFieldListener(1, (_) => laterFieldNotifications++);

      final first = list.ensureLoaded(0);
      await flushAsync();
      expect(requested, [0]);
      final second = list.ensureLoaded(2);

      pageResults[0]!.complete(
        const PageResult<int>([0, 1], totalCount: 4),
      );
      await first.timeout(const Duration(seconds: 2));
      await flushAsync();

      expect(requested, [0, 1]);
      pageResults[1]!.complete(
        const PageResult<int>([2, 3], totalCount: 4),
      );
      await second.timeout(const Duration(seconds: 2));
      expect(laterFieldNotifications, 1);
      expect(list.peek(0), 0);
      expect(list.peek(2), 2);
      list.dispose();
    });

    test('retryPage still starts a retry when a row listener throws',
        () async {
      var calls = 0;
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        autoLoadFirstPage: false,
        loader: (page, size) async {
          calls++;
          if (calls == 1) throw StateError('first request failed');
          return const PageResult<int>([10, 20], totalCount: 2);
        },
      );
      list.addFieldListener(0, (_) {
        throw StateError('row listener failed');
      });

      await list.ensureLoaded(0);
      expect(list.statusAt(0), RxPageStatus.error);
      await list.retryPage(0).timeout(const Duration(seconds: 2));

      expect(calls, 2);
      expect(list.peek(0), 10);
      list.dispose();
    });

    test('invalidate still refreshes and reloads when watched listeners throw',
        () async {
      var loads = 0;
      var globalCalls = 0;
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        autoLoadFirstPage: false,
        loader: (page, size) async {
          loads++;
          return const PageResult<int>([10, 20]);
        },
      );
      await list.ensureLoaded(0);
      list.addFieldListener(0, (_) {
        throw StateError('row listener failed');
      });
      list.addListener((_) {
        globalCalls++;
        throw StateError('length listener failed');
      });

      await list.invalidate().timeout(const Duration(seconds: 2));

      expect(loads, 2);
      expect(globalCalls, 3);
      expect(list.peek(0), 10);
      list.dispose();
    });

    test('global listener errors do not prevent row notification or completion',
        () async {
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        maxCachedPages: 1,
        autoLoadFirstPage: false,
        loader: (page, size) async =>
            PageResult<int>([page * size + 10, page * size + 20]),
      );
      var rowCalls = 0;
      void rowListener(dynamic _) => rowCalls++;
      list.addListener((_) {
        throw StateError('length listener failed');
      });
      list.addFieldListener(0, rowListener);

      await list.ensureLoaded(0).timeout(const Duration(seconds: 2));
      expect(rowCalls, 1);

      // A watched page is intentionally pinned and cannot be evicted.
      // Remove its watcher before loading another page to exercise LRU eviction.
      list.removeFieldListener(0, rowListener);
      await list.ensureLoaded(2).timeout(const Duration(seconds: 2));

      expect(list.peek(0), isNull);
      expect(list.peek(2), 12);
      expect(list.cachedPages, [1],
          reason: 'cache eviction must still run after a length listener throws');
      list.dispose();
    });
  });
}

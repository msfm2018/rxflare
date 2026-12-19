import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('RxPagedList remaining range and watcher coverage', () {
    test('unknown total count loads the next sentinel page', () async {
      final requested = <int>[];
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        autoLoadFirstPage: false,
        loader: (page, size) async {
          requested.add(page);
          return PageResult<int>(
            [page * 2, page * 2 + 1],
            hasMore: true,
          );
        },
      );

      await list.ensureLoaded(0);
      expect(list.peekLength, 3); // includes the next-page sentinel
      await list.ensureLoaded(2);
      expect(requested, [0, 1]);
      expect(list.peekLength, 5); // four loaded items plus the next-page sentinel
      expect(list.peek(2), 2);
      list.dispose();
    });

    test('irrelevant queued pages are dropped when only distant keys are watched',
        () async {
      final firstPage = Completer<PageResult<int>>();
      final requested = <int>[];
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        maxConcurrent: 1,
        loader: (page, size) {
          requested.add(page);
          if (page == 0) return firstPage.future;
          return Future.value(const PageResult<int>([2, 3], totalCount: 4));
        },
      );
      final listener = (dynamic _) {};
      list.addFieldListener(100, listener);
      list.addFieldListener('non-index-key', listener);

      await _flush();
      expect(requested, [0]);
      expect(list[2], isNull); // queue page 1 without forcing it
      firstPage.complete(const PageResult<int>([0, 1], totalCount: 4));
      await _flush();
      await _flush();

      expect(requested, [0]);
      list.removeFieldListener(100, listener);
      list.removeFieldListener('non-index-key', listener);
      list.dispose();
    });

    test('LRU eviction keeps a page with an active field listener', () async {
      final list = RxPagedList<int>(
        pageSize: 2,
        maxCachedPages: 1,
        prefetch: 0,
        autoLoadFirstPage: false,
        loader: (page, size) async => PageResult<int>(
          [page * 2, page * 2 + 1],
          totalCount: 8,
        ),
      );
      final listener = (dynamic _) {};
      list.addFieldListener(0, listener);

      await list.ensureLoaded(0);
      await list.ensureLoaded(2);

      expect(list.cachedPages, containsAll([0, 1]));
      list.removeFieldListener(0, listener);
      list.dispose();
    });
  });
}

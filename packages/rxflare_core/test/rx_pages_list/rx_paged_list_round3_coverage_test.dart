import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('RxPagedList round-three API and range coverage', () {
    test('negative and disposed indices are safe and updateAt reports misses', () async {
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        autoLoadFirstPage: false,
        loader: (page, size) async =>
            PageResult<int>([page * size, page * size + 1], totalCount: 4),
      );

      expect(list[-1], isNull);
      expect(list.statusAt(-1), RxPageStatus.loading);
      expect(list.errorAt(-1), isNull);
      expect(list.peek(-1), isNull);
      expect(list.updateAt(-1, 8), isFalse);
      expect(list.updateAt(0, 8), isFalse);

      await list.ensureLoaded(-1);
      await list.ensureLoaded(0);
      expect(list.updateAt(0, 8), isTrue);
      expect(list.peek(0), 8);

      list.dispose();
      expect(list[0], isNull);
      expect(list.statusAt(0), RxPageStatus.loading);
      expect(list.updateAt(0, 9), isFalse);
      await list.ensureLoaded(0);
      await list.retryPage(0);
    });

    test('ensureLoaded force-loads a page beyond the known total range', () async {
      final requested = <int>[];
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        initialTotalCount: 2,
        autoLoadFirstPage: false,
        loader: (page, size) async {
          requested.add(page);
          return PageResult<int>([page * 10], totalCount: 2);
        },
      );

      await list.ensureLoaded(10);
      expect(requested, [5]);
      expect(list.peek(10), 50);
      expect(list.hasMore, isTrue);
      list.dispose();
    });

    test('failed page completes waiters, exposes error and can be retried', () async {
      var calls = 0;
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        autoLoadFirstPage: false,
        loader: (page, size) async {
          calls++;
          if (calls == 1) throw StateError('page failed');
          return const PageResult<int>([3, 4], totalCount: 2);
        },
      );

      final first = list.ensureLoaded(0);
      await first;
      expect(list.statusAt(0), RxPageStatus.error);
      expect(list.errorAt(0), isA<StateError>());

      await list.retryPage(0);
      expect(list.statusAt(0), RxPageStatus.loaded);
      expect(list.errorAt(0), isNull);
      expect(list.peek(0), 3);
      expect(calls, 2);
      list.dispose();
    });

    test('prefetch at page edges requests adjacent pages', () async {
      final requested = <int>[];
      final list = RxPagedList<int>(
        pageSize: 4,
        prefetch: 1,
        autoLoadFirstPage: false,
        loader: (page, size) async {
          requested.add(page);
          return PageResult<int>(
            [for (var i = 0; i < size; i++) page * size + i],
            totalCount: 12,
          );
        },
      );

      await list.ensureLoaded(0);
      expect(list[3], 3); // near the end of page 0: prefetch page 1
      await _flush();
      expect(requested, containsAll([0, 1]));

      expect(list[4], 4); // near the start of page 1: page 0 is already cached
      await _flush();
      expect(requested, contains(1));
      list.dispose();
    });

    test('unknown total count respects hasMore=false after a page load', () async {
      final list = RxPagedList<int>(
        pageSize: 3,
        prefetch: 0,
        autoLoadFirstPage: false,
        loader: (page, size) async =>
            const PageResult<int>([7], hasMore: false),
      );

      await list.ensureLoaded(0);
      expect(list.peekLength, 1);
      expect(list.hasMore, isFalse);
      expect(list.length, 1);
      list.dispose();
    });

    test('invalidate after dispose is a completed no-op', () async {
      final list = RxPagedList<int>(
        autoLoadFirstPage: false,
        loader: (page, size) async => const PageResult<int>([]),
      );
      list.dispose();
      await list.invalidate();
      expect(list.isDisposed, isTrue);
    });
  });
}

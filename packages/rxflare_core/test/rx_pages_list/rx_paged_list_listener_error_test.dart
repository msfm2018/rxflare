import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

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
      final laterFieldValues = <int?>[];
      list.addFieldListener(0, (_) {
        throw StateError('row listener failed');
      });
      list.addFieldListener(1, (value) => laterFieldValues.add(value as int?));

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
      expect(laterFieldValues, [1]);
      expect(list.peek(0), 0);
      expect(list.peek(2), 2);
      list.dispose();
    });

    test('global listener errors do not prevent row notification or completion',
        () async {
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        autoLoadFirstPage: false,
        loader: (page, size) async =>
            const PageResult<int>([10, 20], totalCount: 2),
      );
      var rowCalls = 0;
      list.addListener((_) {
        throw StateError('length listener failed');
      });
      list.addFieldListener(0, (_) => rowCalls++);

      await list.ensureLoaded(0).timeout(const Duration(seconds: 2));

      expect(list.peek(0), 10);
      expect(rowCalls, 1);
      expect(list.peekLength, 2);
      list.dispose();
    });
  });
}

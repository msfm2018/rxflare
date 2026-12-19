import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('RxPagedList watcher-based queue filtering', () {
    test('drops queued pages unrelated to watched keys and skips non-index keys',
        () async {
      final requested = <int>[];
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 0,
        autoLoadFirstPage: false,
        loader: (page, size) async {
          requested.add(page);
          return PageResult<int>(
            [page * size, page * size + 1],
            totalCount: 6,
          );
        },
      );

      await list.ensureLoaded(0);
      final listener = (dynamic _) {};
      list.addFieldListener('metadata', listener);
      list.addFieldListener(100, listener);

      expect(list[2], isNull);
      await _flush();
      await _flush();

      expect(requested, [0]);
      expect(list.peek(2), isNull);

      list.removeFieldListener('metadata', listener);
      list.removeFieldListener(100, listener);
      list.dispose();
    });

    test('keeps a queued page within the watched page prefetch range', () async {
      final requested = <int>[];
      final list = RxPagedList<int>(
        pageSize: 2,
        prefetch: 1,
        autoLoadFirstPage: false,
        loader: (page, size) async {
          requested.add(page);
          return PageResult<int>(
            [page * size, page * size + 1],
            totalCount: 6,
          );
        },
      );

      await list.ensureLoaded(0);
      final listener = (dynamic _) {};
      list.addFieldListener(0, listener);

      expect(list[2], isNull);
      await _flush();
      await _flush();

      expect(requested, [0, 1]);
      expect(list.peek(2), 2);

      list.removeFieldListener(0, listener);
      list.dispose();
    });
  });
}

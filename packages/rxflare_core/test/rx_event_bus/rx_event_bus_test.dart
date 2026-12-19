import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  // Event bus is global static state; clean between tests where possible.
  // RxEventBus has no public reset, so use unique module names per test.

  group('RxEventBus', () {
    test('on + notify delivers event', () async {
      final received = <String>[];
      final module = 'test_basic_${DateTime.now().microsecondsSinceEpoch}';

      RxEventBus.on<String>(
        module: module,
        eventID: 1,
        callback: (id, uuid, data) async {
          received.add(data);
        },
      );

      RxEventBus.notify(
        module: module,
        eventID: 1,
        data: 'hello',
      );

      await Future.delayed(const Duration(milliseconds: 20));
      expect(received, ['hello']);
    });

    test('multiple listeners receive same event', () async {
      final a = <String>[];
      final b = <String>[];
      final module = 'test_multi_${DateTime.now().microsecondsSinceEpoch}';

      RxEventBus.on<String>(
        module: module,
        eventID: 10,
        callback: (id, uuid, data) async => a.add(data),
      );
      RxEventBus.on<String>(
        module: module,
        eventID: 10,
        callback: (id, uuid, data) async => b.add(data),
      );

      RxEventBus.notify(module: module, eventID: 10, data: 'ping');
      await Future.delayed(const Duration(milliseconds: 20));

      expect(a, ['ping']);
      expect(b, ['ping']);
    });

    test('sticky event is delivered to late subscriber', () async {
      final module = 'test_sticky_${DateTime.now().microsecondsSinceEpoch}';
      final received = <String>[];

      RxEventBus.notify(
        module: module,
        eventID: 2,
        data: 'sticky-data',
        sticky: true,
      );

      RxEventBus.on<String>(
        module: module,
        eventID: 2,
        sticky: true,
        callback: (id, uuid, data) async {
          received.add(data);
        },
      );

      await Future.delayed(const Duration(milliseconds: 30));
      expect(received, ['sticky-data']);
    });

    test('sticky event delivers a null payload to late subscribers', () async {
      final module = 'test_sticky_null_${DateTime.now().microsecondsSinceEpoch}';
      final received = <String?>[];

      RxEventBus.notify<String?>(
        module: module,
        eventID: 3,
        data: null,
        sticky: true,
      );

      RxEventBus.on<String?>(
        module: module,
        eventID: 3,
        sticky: true,
        callback: (id, uuid, data) async {
          received.add(data);
        },
      );

      await Future<void>.delayed(Duration.zero);
      expect(received, [null]);
    });

    test('once listener consumes a sticky event only once', () async {
      final module = 'test_once_sticky_${DateTime.now().microsecondsSinceEpoch}';
      final received = <String>[];

      RxEventBus.notify(
        module: module,
        eventID: 8,
        data: 'cached',
        sticky: true,
      );

      RxEventBus.once<String>(
        module: module,
        eventID: 8,
        sticky: true,
        callback: (id, uuid, data) async => received.add(data),
      );

      await Future<void>.delayed(Duration.zero);
      RxEventBus.notify(module: module, eventID: 8, data: 'next');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(received, ['cached']);
    });

    test('removed listener does not receive a queued sticky callback', () async {
      final module = 'test_removed_sticky_${DateTime.now().microsecondsSinceEpoch}';
      final received = <String>[];
      Future<void> callback(int id, String uuid, String data) async {
        received.add(data);
      }

      RxEventBus.notify(
        module: module,
        eventID: 9,
        data: 'cached',
        sticky: true,
      );
      RxEventBus.on<String>(
        module: module,
        eventID: 9,
        sticky: true,
        callback: callback,
      );

      // Sticky delivery is deferred to a microtask; remove before it runs.
      RxEventBus.off(module: module, eventID: 9, callback: callback);
      await Future<void>.delayed(Duration.zero);

      expect(received, isEmpty);
    });

    test('different eventID does not cross-deliver', () async {
      final module = 'test_id_${DateTime.now().microsecondsSinceEpoch}';
      final received = <int>[];

      RxEventBus.on<int>(
        module: module,
        eventID: 1,
        callback: (id, uuid, data) async => received.add(data),
      );

      RxEventBus.notify(module: module, eventID: 2, data: 99);
      await Future.delayed(const Duration(milliseconds: 20));
      expect(received, isEmpty);

      RxEventBus.notify(module: module, eventID: 1, data: 42);
      await Future.delayed(const Duration(milliseconds: 20));
      expect(received, [42]);
    });

    test('token-based offByToken removes listener', () async {
      final module = 'test_off_${DateTime.now().microsecondsSinceEpoch}';
      final received = <String>[];
      final token = EventToken();

      RxEventBus.on<String>(
        module: module,
        eventID: 5,
        token: token,
        callback: (id, uuid, data) async => received.add(data),
      );

      RxEventBus.notify(module: module, eventID: 5, data: 'first');
      await Future.delayed(const Duration(milliseconds: 20));
      expect(received, ['first']);

      RxEventBus.offByToken(token);

      RxEventBus.notify(module: module, eventID: 5, data: 'second');
      await Future.delayed(const Duration(milliseconds: 20));
      expect(received, ['first']);
    });

    test('clearAll removes listeners', () async {
      final module = 'test_clear_${DateTime.now().microsecondsSinceEpoch}';
      final received = <String>[];

      RxEventBus.on<String>(
        module: module,
        eventID: 7,
        callback: (id, uuid, data) async => received.add(data),
      );

      RxEventBus.clearAll();

      RxEventBus.notify(module: module, eventID: 7, data: 'should-not-arrive');
      await Future.delayed(const Duration(milliseconds: 20));
      expect(received, isEmpty);
    });
  });
}

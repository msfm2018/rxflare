import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  setUp(RxEventBus.clearAll);
  tearDown(RxEventBus.clearAll);

  String module() => 'advanced_${DateTime.now().microsecondsSinceEpoch}';

  group('RxEventBus advanced dispatch', () {
    test('once listener unregisters itself after the first event', () async {
      final received = <String>[];
      final name = module();
      final delivered = Completer<void>();

      RxEventBus.once<String>(
        module: name,
        eventID: 1,
        callback: (id, uuid, data) async {
          received.add(data);
          if (!delivered.isCompleted) delivered.complete();
        },
      );

      RxEventBus.notify(module: name, eventID: 1, data: 'first');
      RxEventBus.notify(module: name, eventID: 1, data: 'second');

      await delivered.future;
      await Future<void>.delayed(Duration.zero);

      expect(received, ['first']);
    });

    test('off removes only the requested callback', () async {
      final name = module();
      final first = <String>[];
      final second = <String>[];

      EventCallback<String> firstListener = (id, uuid, data) async {
        first.add(data);
      };
      EventCallback<String> secondListener = (id, uuid, data) async {
        second.add(data);
      };

      RxEventBus.on<String>(
        module: name,
        eventID: 2,
        callback: firstListener,
      );
      RxEventBus.on<String>(
        module: name,
        eventID: 2,
        callback: secondListener,
      );
      RxEventBus.off(
        module: name,
        eventID: 2,
        callback: firstListener,
      );

      final delivered = Completer<void>();
      RxEventBus.on<String>(
        module: name,
        eventID: 2,
        callback: (id, uuid, data) async {
          if (!delivered.isCompleted) delivered.complete();
        },
      );
      RxEventBus.notify(module: name, eventID: 2, data: 'event');
      await delivered.future;

      expect(first, isEmpty);
      expect(second, ['event']);
    });

    test('priority orders queued events high then normal then low', () async {
      final name = module();
      final order = <String>[];
      final started = Completer<void>();
      final release = Completer<void>();
      final finished = Completer<void>();

      RxEventBus.on<String>(
        module: name,
        eventID: 3,
        callback: (id, uuid, data) async {
          if (data == 'block') {
            if (!started.isCompleted) started.complete();
            await release.future;
            return;
          }
          order.add(data);
          if (data == 'low' && !finished.isCompleted) finished.complete();
        },
      );

      RxEventBus.notify(
        module: name,
        eventID: 3,
        data: 'block',
        priority: EventPriority.normal,
        parallel: false,
      );
      await started.future;

      RxEventBus.notify(
        module: name,
        eventID: 3,
        data: 'low',
        priority: EventPriority.low,
        parallel: false,
      );
      RxEventBus.notify(
        module: name,
        eventID: 3,
        data: 'normal',
        priority: EventPriority.normal,
        parallel: false,
      );
      RxEventBus.notify(
        module: name,
        eventID: 3,
        data: 'high',
        priority: EventPriority.high,
        parallel: false,
      );

      release.complete();
      await finished.future;

      expect(order, ['high', 'normal', 'low']);
    });

    test('sequential dispatch waits for each async listener', () async {
      final name = module();
      final firstStarted = Completer<void>();
      final releaseFirst = Completer<void>();
      final secondFinished = Completer<void>();
      var secondCalled = false;

      RxEventBus.on<String>(
        module: name,
        eventID: 4,
        callback: (id, uuid, data) async {
          if (!firstStarted.isCompleted) firstStarted.complete();
          await releaseFirst.future;
        },
      );
      RxEventBus.on<String>(
        module: name,
        eventID: 4,
        callback: (id, uuid, data) async {
          secondCalled = true;
          if (!secondFinished.isCompleted) secondFinished.complete();
        },
      );

      RxEventBus.notify(
        module: name,
        eventID: 4,
        data: 'payload',
        parallel: false,
      );
      await firstStarted.future;
      expect(secondCalled, isFalse);

      releaseFirst.complete();
      await secondFinished.future;
      expect(secondCalled, isTrue);
    });

    test('parallel dispatch uses the listener snapshot for the current event', () async {
      final name = module();
      final calls = <String>[];
      final done = Completer<void>();
      late EventCallback<String> second;

      RxEventBus.on<String>(
        module: name,
        eventID: 31,
        callback: (id, uuid, data) async {
          calls.add('first');
          RxEventBus.off(module: name, eventID: 31, callback: second);
          if (!done.isCompleted) done.complete();
        },
      );
      second = (id, uuid, data) async {
        calls.add('second');
      };
      RxEventBus.on<String>(
        module: name,
        eventID: 31,
        callback: second,
      );

      RxEventBus.notify(module: name, eventID: 31, data: 'snapshot');
      await done.future;
      await Future<void>.delayed(Duration.zero);

      expect(calls, containsAllInOrder(['first', 'second']));
    });

    test('sequential dispatch skips a listener removed by an earlier callback',
        () async {
      final name = module();
      final calls = <String>[];
      final done = Completer<void>();
      late EventCallback<String> second;

      RxEventBus.on<String>(
        module: name,
        eventID: 32,
        callback: (id, uuid, data) async {
          calls.add('first');
          RxEventBus.off(module: name, eventID: 32, callback: second);
          if (!done.isCompleted) done.complete();
        },
      );
      second = (id, uuid, data) async {
        calls.add('second');
      };
      RxEventBus.on<String>(
        module: name,
        eventID: 32,
        callback: second,
      );

      RxEventBus.notify(
        module: name,
        eventID: 32,
        data: 'sequential',
        parallel: false,
      );
      await done.future;
      await Future<void>.delayed(Duration.zero);

      expect(calls, ['first']);
    });

    test('callback errors do not prevent later queued events', () async {
      final name = module();
      final received = <String>[];
      final finished = Completer<void>();

      RxEventBus.on<String>(
        module: name,
        eventID: 5,
        callback: (id, uuid, data) async {
          if (data == 'bad') throw StateError('expected test error');
          received.add(data);
          if (!finished.isCompleted) finished.complete();
        },
      );

      RxEventBus.notify(module: name, eventID: 5, data: 'bad');
      RxEventBus.notify(module: name, eventID: 5, data: 'good');

      await finished.future;
      expect(received, ['good']);
    });

    test('delayed event is dispatched after its delay', () async {
      final name = module();
      final received = Completer<String>();

      RxEventBus.on<String>(
        module: name,
        eventID: 6,
        callback: (id, uuid, data) async {
          if (!received.isCompleted) received.complete(data);
        },
      );

      RxEventBus.notify(
        module: name,
        eventID: 6,
        data: 'later',
        delay: const Duration(milliseconds: 5),
      );

      expect(received.isCompleted, isFalse);
      expect(await received.future, 'later');
    });

    test('delayed sticky events are not replayed before their dispatch time',
        () async {
      final name = module();
      final received = <String>[];

      RxEventBus.notify(
        module: name,
        eventID: 10,
        data: 'delayed',
        sticky: true,
        delay: const Duration(milliseconds: 30),
      );

      RxEventBus.on<String>(
        module: name,
        eventID: 10,
        sticky: true,
        callback: (id, uuid, data) async {
          received.add(data);
        },
      );

      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(received, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(received, ['delayed']);
    });

    test('clearAll cancels delayed events that have not entered the queue',
        () async {
      final name = module();
      var calls = 0;

      RxEventBus.notify(
        module: name,
        eventID: 8,
        data: 'must not arrive',
        delay: const Duration(milliseconds: 20),
      );

      RxEventBus.clearAll();

      // A listener registered after clearAll must not receive the old task.
      RxEventBus.on<String>(
        module: name,
        eventID: 8,
        callback: (id, uuid, data) async {
          calls++;
        },
      );

      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(calls, 0);
    });

    test('clearAll stops remaining listeners in an active sequential event',
        () async {
      final name = module();
      final firstStarted = Completer<void>();
      final releaseFirst = Completer<void>();
      final firstFinished = Completer<void>();
      var secondCalled = false;

      RxEventBus.on<String>(
        module: name,
        eventID: 9,
        callback: (id, uuid, data) async {
          if (!firstStarted.isCompleted) firstStarted.complete();
          await releaseFirst.future;
          if (!firstFinished.isCompleted) firstFinished.complete();
        },
      );
      RxEventBus.on<String>(
        module: name,
        eventID: 9,
        callback: (id, uuid, data) async {
          secondCalled = true;
        },
      );

      RxEventBus.notify(
        module: name,
        eventID: 9,
        data: 'payload',
        parallel: false,
      );
      await firstStarted.future;

      RxEventBus.clearAll();
      releaseFirst.complete();
      await firstFinished.future;
      await Future<void>.delayed(Duration.zero);

      expect(secondCalled, isFalse);
    });

    test('clearAll stops parallel listeners that have not started yet',
        () async {
      final name = module();
      final firstFinished = Completer<void>();
      var secondCalled = false;

      RxEventBus.on<String>(
        module: name,
        eventID: 11,
        callback: (id, uuid, data) async {
          RxEventBus.clearAll();
          if (!firstFinished.isCompleted) firstFinished.complete();
        },
      );
      RxEventBus.on<String>(
        module: name,
        eventID: 11,
        callback: (id, uuid, data) async {
          secondCalled = true;
        },
      );

      RxEventBus.notify(
        module: name,
        eventID: 11,
        data: 'payload',
        parallel: true,
      );

      await firstFinished.future;
      await Future<void>.delayed(Duration.zero);

      expect(secondCalled, isFalse,
          reason: 'clearAll must prevent not-yet-started parallel callbacks');
    });

    test('event id, uuid and payload are forwarded unchanged', () async {
      final name = module();
      final received = Completer<List<Object?>>();

      RxEventBus.on<String>(
        module: name,
        eventID: 77,
        callback: (id, uuid, data) async {
          if (!received.isCompleted) {
            received.complete([id, uuid, data]);
          }
        },
      );

      RxEventBus.notify(
        module: name,
        eventID: 77,
        uuid: 'event-uuid',
        data: 'payload',
      );

      expect(await received.future, [77, 'event-uuid', 'payload']);
    });
  });
}

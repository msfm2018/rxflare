import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

class _IntState extends RxState<int> {
  _IntState(super.value);

  void assign(dynamic value) => update(value);
}

class _DoubleState extends RxState<double> {
  _DoubleState(super.value);

  void assign(dynamic value) => update(value);
}

void main() {
  group('remaining core edge coverage', () {
    test('numeric updates convert double to int and int to double', () {
      final integer = _IntState(1);
      integer.assign(3.75);
      expect(integer.value, 3);

      final decimal = _DoubleState(1.0);
      decimal.assign(4);
      expect(decimal.value, 4.0);
    });

    test('DI not-found exception exposes its key in the message', () {
      const key = RxKey(String, 'missing-service');
      final error = RxDINotFoundException(key);

      expect(
        error.toString(),
        'RxDINotFoundException: Dependency not found: $key',
      );
    });

    test('duplicate event callbacks are registered only once', () async {
      final module = 'coverage_duplicate';
      final received = <String>[];
      EventCallback<String> listener = (id, uuid, data) async {
        received.add(data);
      };

      RxEventBus.clearAll();
      RxEventBus.on<String>(
        module: module,
        eventID: 1,
        callback: listener,
      );
      RxEventBus.on<String>(
        module: module,
        eventID: 1,
        callback: listener,
      );

      RxEventBus.notify(module: module, eventID: 1, data: 'once');
      await Future<void>.delayed(Duration.zero);

      expect(received, ['once']);

      RxEventBus.off(module: module, eventID: 1);
      received.clear();
      RxEventBus.notify(module: module, eventID: 1, data: 'removed');
      await Future<void>.delayed(Duration.zero);
      expect(received, isEmpty);
      RxEventBus.clearAll();
    });

    test('sticky event is delivered to a later sticky subscriber', () async {
      const module = 'coverage_sticky';
      final received = Completer<List<Object?>>();

      RxEventBus.clearAll();
      RxEventBus.notify(
        module: module,
        eventID: 2,
        data: 'cached',
        uuid: 'original',
        sticky: true,
      );
      await Future<void>.delayed(Duration.zero);

      RxEventBus.on<String>(
        module: module,
        eventID: 2,
        sticky: true,
        callback: (id, uuid, data) async {
          if (!received.isCompleted) {
            received.complete([id, uuid, data]);
          }
        },
      );

      expect(await received.future, [2, 'sticky', 'cached']);
      RxEventBus.clearAll();
    });

    test('effect removes field subscriptions that are no longer read',
        () async {
      final state = RxState<Map<String, int>>({'a': 1, 'b': 2});
      final useA = true.rx;
      var runs = 0;

      final stop = effect(() {
        runs++;
        state.getItem(useA.value ? 'a' : 'b');
      });

      useA.value = false;
      await Future<void>.delayed(Duration.zero);
      expect(runs, 2);

      state.updateField(
        'a',
        10,
        mapCopier: (source) => Map<String, int>.from(source),
      );
      await Future<void>.delayed(Duration.zero);
      expect(runs, 2, reason: 'the old field dependency must be removed');

      state.updateField(
        'b',
        20,
        mapCopier: (source) => Map<String, int>.from(source),
      );
      await Future<void>.delayed(Duration.zero);
      expect(runs, 3);

      stop();
    });
  });
}

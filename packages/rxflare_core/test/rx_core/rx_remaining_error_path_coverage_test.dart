import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

class _NumState extends RxState<num> {
  _NumState(super.value);
  void assign(dynamic value) => update(value);
}

void main() {
  group('remaining error-path coverage', () {
    test('generic num state rejects unsupported non-numeric assignments', () {
      final state = _NumState(3);
      state.assign('not numeric');
      expect(state.value, 3);
    });

    test('RxMap rethrows the first listener error after notifying a new key', () {
      final map = RxMap<String, int>({'existing': 1});
      map.addFieldListener('new-key', (_) {
        throw StateError('field listener failed');
      });

      expect(
        () => map['new-key'] = 2,
        throwsA(isA<StateError>()),
      );
      expect(map.value['new-key'], 2);
      map.dispose();
    });

    test('serial event dispatch catches a listener error and continues', () async {
      const module = 'round6_serial_error';
      final received = <String>[];
      RxEventBus.clearAll();

      RxEventBus.on<String>(
        module: module,
        eventID: 1,
        callback: (id, uuid, data) async {
          if (data == 'bad') throw StateError('serial callback failure');
          received.add(data);
        },
      );

      RxEventBus.notify(
        module: module,
        eventID: 1,
        data: 'bad',
        parallel: false,
      );
      RxEventBus.notify(
        module: module,
        eventID: 1,
        data: 'good',
        parallel: false,
      );
      await Future<void>.delayed(const Duration(milliseconds: 1));

      expect(received, ['good']);
      RxEventBus.clearAll();
    });

    test('sticky callback errors are contained by the event bus', () async {
      const module = 'round6_sticky_error';
      RxEventBus.clearAll();
      RxEventBus.notify(
        module: module,
        eventID: 2,
        data: 'cached',
        sticky: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 1));

      RxEventBus.on<String>(
        module: module,
        eventID: 2,
        sticky: true,
        callback: (id, uuid, data) async {
          throw StateError('sticky callback failure');
        },
      );
      await Future<void>.delayed(const Duration(milliseconds: 1));
      RxEventBus.clearAll();
    });
  });
}

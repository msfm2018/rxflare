import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('batch error handling', () {
    test('a throwing listener does not drop notifications for other states',
        () {
      final a = 0.rx;
      final b = 0.rx;
      var bCalls = 0;
      a.bind((_) => throw StateError('a listener failed'));
      b.bind((_) => bCalls++);

      expect(
        () => batch(() {
          a.value = 1;
          b.value = 1;
        }),
        throwsA(isA<StateError>()),
      );

      expect(bCalls, 1, reason: 'b changed in the batch, so it must be notified');
      expect(RxBatch.isBatching, isFalse);
    });

    test('the batch is closed and later writes notify normally after an error',
        () {
      final a = 0.rx;
      var calls = 0;
      a.bind((_) => calls++);

      expect(
        () => batch(() {
          a.value = 1;
          throw StateError('inside batch');
        }),
        throwsA(isA<StateError>()),
      );
      expect(calls, 1, reason: 'writes made before the error are still flushed');

      a.value = 2;
      expect(calls, 2);
    });

    test('callback error is preserved when a listener also throws', () {
      final a = 0.rx;
      final b = 0.rx;
      var bCalls = 0;

      a.bind((_) => throw ArgumentError('listener failed'));
      b.bind((_) => bCalls++);

      expect(
        () => batch(() {
          a.value = 1;
          b.value = 1;
          throw StateError('batch callback failed');
        }),
        throwsA(isA<StateError>()),
      );

      expect(
        bCalls,
        1,
        reason: 'a listener error must not prevent other pending notifications',
      );
      expect(RxBatch.isBatching, isFalse);
    });

    test('nested batches flush once, at the outermost end', () {
      final a = 0.rx;
      var calls = 0;
      a.bind((_) => calls++);
      batch(() {
        batch(() => a.value = 1);
        expect(calls, 0);
        a.value = 2;
      });
      expect(calls, 1);
    });
  });
}

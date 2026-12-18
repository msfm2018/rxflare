import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('Rx widget error handling', () {
    testWidgets(
      'keeps its subscriptions in sync when the builder throws',
      (tester) async {
        final a = 0.rx;
        final b = 0.rx;
        var shouldThrow = true;

        await tester.pumpWidget(
          Rx(() {
            if (a.value == 0) {
              return const Text('idle', textDirection: TextDirection.ltr);
            }
            // Dependency on `b` is collected *before* the builder throws.
            final bValue = b.value;
            if (shouldThrow) throw StateError('boom');
            return Text('b=$bValue', textDirection: TextDirection.ltr);
          }),
        );
        expect(find.text('idle'), findsOneWidget);

        a.value = 1;
        await tester.pump();
        expect(tester.takeException(), isA<StateError>());

        // The widget must now be listening to `b`, so this recovers the UI.
        shouldThrow = false;
        b.value = 1;
        await tester.pump();

        expect(find.text('b=1'), findsOneWidget);
      },
    );
  });
}

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  testWidgets('RxBuilder rebuilds when a read dependency changes',
      (tester) async {
    final count = 0.rx;

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RxBuilder(
          builder: (_) => Text('count=${count.value}'),
        ),
      ),
    );

    expect(find.text('count=0'), findsOneWidget);

    count.value = 1;
    await tester.pump();

    expect(find.text('count=1'), findsOneWidget);
  });
}

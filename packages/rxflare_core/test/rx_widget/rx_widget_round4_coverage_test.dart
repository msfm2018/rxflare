import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('Rx widget remaining lifecycle coverage', () {
    testWidgets('automatic tracking removes fields no longer read',
        (tester) async {
      final state = RxState<Map<String, int>>({'a': 1, 'b': 2});
      var readA = true;
      var builds = 0;

      Widget view() => Directionality(
            textDirection: TextDirection.ltr,
            child: Rx(() {
              builds++;
              final key = readA ? 'a' : 'b';
              return Text('${state.getItem(key)}');
            }),
          );

      await tester.pumpWidget(view());
      expect(find.text('1'), findsOneWidget);

      readA = false;
      await tester.pumpWidget(view());
      expect(find.text('2'), findsOneWidget);
      builds = 0;

      state.updateField('a', 10, mapCopier: (source) => Map<String, int>.from(source));
      await tester.pump();
      expect(builds, 0, reason: 'the old field listener should be removed');

      state.updateField('b', 20, mapCopier: (source) => Map<String, int>.from(source));
      await tester.pump();
      expect(builds, 1);
      expect(find.text('20'), findsOneWidget);
    });

    testWidgets('switching automatic field tracking to manual clears fields',
        (tester) async {
      final state = RxState<Map<String, int>>({'a': 1});
      var builds = 0;

      Widget automatic() => Directionality(
            textDirection: TextDirection.ltr,
            child: Rx(() {
              builds++;
              return Text('${state.getItem('a')}');
            }),
          );

      Widget manual() => Directionality(
            textDirection: TextDirection.ltr,
            child: Rx.custom(
              deps: [state],
              builder: () {
                builds++;
                return Text('${state.getItem('a')}');
              },
            ),
          );

      await tester.pumpWidget(automatic());
      await tester.pumpWidget(manual());
      builds = 0;

      state.updateField('a', 2, mapCopier: (source) => Map<String, int>.from(source));
      await tester.pump();
      expect(builds, 0,
          reason: 'manual state-level tracking must not retain old field listeners');
      expect(find.text('1'), findsOneWidget);

      state.value = {'a': 3};
      await tester.pump();
      expect(builds, 1);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('changing the manual dependency list replaces listeners',
        (tester) async {
      final first = 0.rx;
      final second = 0.rx;
      var useFirst = true;
      var builds = 0;

      Widget view() => Directionality(
            textDirection: TextDirection.ltr,
            child: Rx.custom(
              deps: [if (useFirst) first else second],
              builder: () {
                builds++;
                return Text(useFirst ? 'first=${first.value}' : 'second=${second.value}');
              },
            ),
          );

      await tester.pumpWidget(view());
      useFirst = false;
      await tester.pumpWidget(view());
      builds = 0;

      first.value = 1;
      await tester.pump();
      expect(builds, 0);

      second.value = 2;
      await tester.pump();
      expect(builds, 1);
      expect(find.text('second=2'), findsOneWidget);
    });

    testWidgets('refresh during build is deferred and coalesced',
        (tester) async {
      final count = 0.rx;
      var childBuilds = 0;
      var mutateDuringParentBuild = false;
      late StateSetter rebuildParent;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            rebuildParent = setState;
            if (mutateDuringParentBuild) {
              mutateDuringParentBuild = false;
              count.value = 1;
              count.value = 2;
            }
            return Directionality(
              textDirection: TextDirection.ltr,
              child: Rx(() {
                childBuilds++;
                return Text('count=${count.value}');
              }),
            );
          },
        ),
      );

      childBuilds = 0;
      mutateDuringParentBuild = true;
      rebuildParent(() {});
      await tester.pump();
      await tester.pump();

      expect(find.text('count=2'), findsOneWidget);
      expect(childBuilds, 2,
          reason: 'one parent rebuild plus one coalesced deferred refresh');
    });

    testWidgets('Obx supports automatic and explicit dependencies',
        (tester) async {
      final automatic = 0.rx;
      final manual = 0.rx;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              Obx(() => Text('auto=${automatic.value}')),
              Obx.custom(
                deps: [manual],
                builder: () => Text('manual=${manual.value}'),
              ),
            ],
          ),
        ),
      );

      expect(find.text('auto=0'), findsOneWidget);
      expect(find.text('manual=0'), findsOneWidget);

      automatic.value = 1;
      manual.value = 2;
      await tester.pump();

      expect(find.text('auto=1'), findsOneWidget);
      expect(find.text('manual=2'), findsOneWidget);
    });
  });
}

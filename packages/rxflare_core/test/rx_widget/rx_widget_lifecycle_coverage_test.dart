import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('Rx widget dependency lifecycle', () {
    testWidgets('custom Rx rebuilds only for explicitly listed dependencies',
        (tester) async {
      final watched = 0.rx;
      final unlisted = 0.rx;
      var builds = 0;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Rx.custom(
            deps: [watched],
            builder: () {
              builds++;
              return Text(
                'watched=${watched.value}, unlisted=${unlisted.value}',
              );
            },
          ),
        ),
      );

      expect(find.text('watched=0, unlisted=0'), findsOneWidget);
      builds = 0;

      unlisted.value = 1;
      await tester.pump();
      expect(builds, 0);
      expect(find.text('watched=0, unlisted=0'), findsOneWidget);

      watched.value = 1;
      await tester.pump();
      expect(builds, 1);
      expect(find.text('watched=1, unlisted=1'), findsOneWidget);
    });

    testWidgets('switching from manual to automatic tracking replaces listeners',
        (tester) async {
      final manual = 0.rx;
      final automatic = 0.rx;
      var builds = 0;

      Widget view({required bool useManual}) {
        return Directionality(
          textDirection: TextDirection.ltr,
          child: useManual
              ? Rx.custom(
                  deps: [manual],
                  builder: () {
                    builds++;
                    return Text(
                      'm=${manual.value}, a=${automatic.value}',
                    );
                  },
                )
              : Rx(() {
                  builds++;
                  return Text(
                    'm=${manual.value}, a=${automatic.value}',
                  );
                }),
        );
      }

      await tester.pumpWidget(view(useManual: true));
      builds = 0;

      automatic.value = 1;
      await tester.pump();
      expect(builds, 0);

      await tester.pumpWidget(view(useManual: false));
      builds = 0;

      automatic.value = 2;
      await tester.pump();
      expect(builds, 1);
      expect(find.text('m=0, a=2'), findsOneWidget);

      builds = 0;
      manual.value = 1;
      await tester.pump();
      expect(builds, 1);
    });

    testWidgets('switching from automatic to manual tracking drops old fields',
        (tester) async {
      final state = RxState<Map<String, int>>({'a': 1, 'b': 2});
      var builds = 0;

      Widget view({required bool useManual}) {
        return Directionality(
          textDirection: TextDirection.ltr,
          child: useManual
              ? Rx.custom(
                  deps: [state],
                  builder: () {
                    builds++;
                    return Text('a=${state.value['a']}');
                  },
                )
              : Rx(() {
                  builds++;
                  return Text('a=${state.value['a']}');
                }),
        );
      }

      await tester.pumpWidget(view(useManual: false));
      builds = 0;

      await tester.pumpWidget(view(useManual: true));
      builds = 0;

      state.updateField(
        'a',
        2,
        mapCopier: (source) => Map<String, int>.of(source.cast<String, int>()),
      );
      await tester.pump();
      expect(
        builds,
        0,
        reason: 'manual state-level dependencies must not retain old field listeners',
      );

      state.value = {'a': 3, 'b': 2};
      await tester.pump();
      expect(builds, 1);
      expect(find.text('a=3'), findsOneWidget);
    });

    testWidgets('disposing an Rx widget removes its state subscriptions',
        (tester) async {
      final state = 0.rx;
      var builds = 0;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Rx(() {
            builds++;
            return Text('${state.value}');
          }),
        ),
      );

      await tester.pumpWidget(const SizedBox());
      builds = 0;

      state.value = 1;
      await tester.pump();

      expect(builds, 0);
    });
  });
}

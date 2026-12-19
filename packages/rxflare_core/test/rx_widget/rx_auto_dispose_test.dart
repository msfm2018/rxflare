import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

class _Host extends StatefulWidget {
  const _Host({required this.onReady});

  final ValueChanged<_HostState> onReady;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with RxAutoDispose<_Host> {
  late final RxState<int> count;

  @override
  void initState() {
    super.initState();
    count = 0.rx.autoDispose(this);
    widget.onReady(this);
  }

  void registerAfterUnmount(Disposable disposable) => register(disposable);

  @override
  Widget build(BuildContext context) => const SizedBox();
}

class _ProbeDisposable implements Disposable {
  bool disposed = false;

  @override
  void dispose() => disposed = true;
}

class _Service implements Disposable {
  bool disposed = false;

  @override
  void dispose() => disposed = true;
}

void main() {
  setUp(RxDI.reset);
  tearDown(RxDI.reset);

  testWidgets('RxAutoDispose releases registered state and callbacks',
      (tester) async {
    late _HostState host;
    var callbackCalls = 0;

    await tester.pumpWidget(_Host(
      onReady: (state) {
        host = state;
        (() => callbackCalls++).autoDispose(state);
      },
    ));

    expect(host.count.isDisposed, isFalse);

    await tester.pumpWidget(const SizedBox());

    expect(host.count.isDisposed, isTrue);
    expect(callbackCalls, 1);
  });

  testWidgets('resources registered after disposal are disposed immediately',
      (tester) async {
    late _HostState host;

    await tester.pumpWidget(_Host(onReady: (state) => host = state));
    await tester.pumpWidget(const SizedBox());

    final probe = _ProbeDisposable();
    host.registerAfterUnmount(probe);

    expect(probe.disposed, isTrue);
  });

  testWidgets('RxProvider registers dependency and removes it on unmount',
      (tester) async {
    final service = _Service();

    await tester.pumpWidget(
      RxProvider<_Service>(
        dependency: service,
        name: 'screen',
        child: const SizedBox(),
      ),
    );

    expect(identical(RxDI.find<_Service>(name: 'screen'), service), isTrue);
    expect(service.disposed, isFalse);

    await tester.pumpWidget(const SizedBox());

    expect(RxDI.isRegistered<_Service>(name: 'screen'), isFalse);
    expect(service.disposed, isTrue);
  });
}

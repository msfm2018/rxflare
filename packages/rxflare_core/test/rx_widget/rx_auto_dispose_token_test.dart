import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

class _TokenHost extends StatefulWidget {
  const _TokenHost({required this.onReady});

  final ValueChanged<_TokenHostState> onReady;

  @override
  State<_TokenHost> createState() => _TokenHostState();
}

class _TokenHostState extends State<_TokenHost> with RxAutoDispose<_TokenHost> {
  EventToken createToken() => autoDisposeToken();

  @override
  void initState() {
    super.initState();
    widget.onReady(this);
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  testWidgets('auto-disposed event tokens unregister listeners on unmount',
      (tester) async {
    final module = 'auto_dispose_token_${DateTime.now().microsecondsSinceEpoch}';
    final received = <String>[];
    late _TokenHostState host;

    await tester.pumpWidget(_TokenHost(onReady: (state) => host = state));

    final extensionToken = EventToken().autoDispose(host);
    final hostToken = host.createToken();

    RxEventBus.on<String>(
      module: module,
      eventID: 1,
      token: extensionToken,
      callback: (_, __, data) async {
        received.add(data);
      },
    );
    RxEventBus.on<String>(
      module: module,
      eventID: 2,
      token: hostToken,
      callback: (_, __, data) async {
        received.add(data);
      },
    );

    // Both subscriptions are active before the host is disposed.
    RxEventBus.notify(module: module, eventID: 1, data: 'extension');
    RxEventBus.notify(module: module, eventID: 2, data: 'host');
    await tester.idle();
    expect(received, unorderedEquals(['extension', 'host']));

    received.clear();
    await tester.pumpWidget(const SizedBox());

    // Disposing the host must unregister both tokens.
    RxEventBus.notify(module: module, eventID: 1, data: 'extension');
    RxEventBus.notify(module: module, eventID: 2, data: 'host');
    await tester.idle();

    expect(received, isEmpty);
    RxEventBus.clearAll();
  });
}

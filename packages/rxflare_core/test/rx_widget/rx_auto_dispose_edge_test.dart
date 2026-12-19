import 'dart:async';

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
  @override
  void initState() {
    super.initState();
    widget.onReady(this);
  }

  void add(Disposable disposable) => register(disposable);

  @override
  Widget build(BuildContext context) => const SizedBox();
}

class _Recorder implements Disposable {
  _Recorder(this.id, this.events);

  final int id;
  final List<int> events;

  @override
  void dispose() => events.add(id);
}

class _ValueEqualDisposable implements Disposable {
  _ValueEqualDisposable(this.id, this.events);

  final int id;
  final List<int> events;

  @override
  void dispose() => events.add(id);

  @override
  bool operator ==(Object other) => other is _ValueEqualDisposable;

  @override
  int get hashCode => 1;
}

class _ThrowingDisposable implements Disposable {
  @override
  void dispose() => throw StateError('dispose failed');
}

void main() {
  testWidgets('disposables are released once in reverse registration order',
      (tester) async {
    final events = <int>[];
    final first = _Recorder(1, events);
    final second = _Recorder(2, events);

    await tester.pumpWidget(_Host(onReady: (state) {
      state.add(first);
      state.add(first);
      state.add(second);
    }));

    await tester.pumpWidget(const SizedBox());

    expect(events, [2, 1]);
  });

  testWidgets('distinct value-equal disposables are both released',
      (tester) async {
    final events = <int>[];
    final first = _ValueEqualDisposable(1, events);
    final second = _ValueEqualDisposable(2, events);

    await tester.pumpWidget(_Host(onReady: (state) {
      state.add(first);
      state.add(second);
    }));

    await tester.pumpWidget(const SizedBox());

    expect(events, [2, 1]);
  });

  testWidgets('a throwing disposer does not prevent later cleanup',
      (tester) async {
    final events = <int>[];

    await tester.pumpWidget(_Host(onReady: (state) {
      state.add(_Recorder(1, events));
      state.add(_ThrowingDisposable());
      state.add(_Recorder(3, events));
    }));

    await tester.pumpWidget(const SizedBox());

    expect(events, [3, 1]);
  });

  testWidgets('RxFuture can be registered for automatic disposal',
      (tester) async {
    final future = RxFuture<int>(
      (_) => Completer<int>().future,
      skipInitialRequest: true,
    );

    await tester.pumpWidget(_Host(onReady: (state) {
      future.autoDispose(state);
    }));

    expect(future.isDisposed, isFalse);

    await tester.pumpWidget(const SizedBox());

    expect(future.isDisposed, isTrue);
  });
}

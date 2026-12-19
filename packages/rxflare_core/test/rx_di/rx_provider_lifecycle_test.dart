import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

class _Service implements Disposable {
  bool disposed = false;

  @override
  void dispose() => disposed = true;
}

class _ThrowingService implements Disposable {
  @override
  void dispose() => throw StateError('dispose failed');
}

void main() {
  setUp(RxDI.reset);
  tearDown(RxDI.reset);

  testWidgets('RxProvider replaces and disposes an updated dependency',
      (tester) async {
    final first = _Service();
    final second = _Service();

    await tester.pumpWidget(
      RxProvider<_Service>(
        dependency: first,
        name: 'screen',
        child: const SizedBox(),
      ),
    );

    await tester.pumpWidget(
      RxProvider<_Service>(
        dependency: second,
        name: 'screen',
        child: const SizedBox(),
      ),
    );

    expect(first.disposed, isTrue);
    expect(identical(RxDI.find<_Service>(name: 'screen'), second), isTrue);
    expect(second.disposed, isFalse);

    await tester.pumpWidget(const SizedBox());

    expect(RxDI.isRegistered<_Service>(name: 'screen'), isFalse);
    expect(second.disposed, isTrue);
  });

  testWidgets('RxProvider can rename the same dependency without disposing it',
      (tester) async {
    final service = _Service();

    await tester.pumpWidget(
      RxProvider<_Service>(
        dependency: service,
        name: 'old',
        child: const SizedBox(),
      ),
    );

    await tester.pumpWidget(
      RxProvider<_Service>(
        dependency: service,
        name: 'new',
        child: const SizedBox(),
      ),
    );

    expect(RxDI.isRegistered<_Service>(name: 'old'), isFalse);
    expect(identical(RxDI.find<_Service>(name: 'new'), service), isTrue);
    expect(service.disposed, isFalse);

    await tester.pumpWidget(const SizedBox());
    expect(service.disposed, isTrue);
  });

  test('RxDI removes a registration even when disposal throws', () {
    RxDI.put(_ThrowingService());

    expect(
      () => RxDI.delete<_ThrowingService>(),
      throwsA(isA<StateError>()),
    );
    expect(RxDI.isRegistered<_ThrowingService>(), isFalse);
  });
}

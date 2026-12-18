import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

class _Counter {
  int value = 0;
}

class _DisposableService implements Disposable {
  bool disposed = false;
  @override
  void dispose() => disposed = true;
}

void main() {
  setUp(() {
    RxDI.reset();
  });

  tearDown(() {
    RxDI.reset();
  });

  group('RxDI', () {
    test('put and find singleton', () {
      final c = _Counter();
      RxDI.put(c);

      final found = RxDI.find<_Counter>();
      expect(identical(found, c), isTrue);
      found.value = 5;
      expect(RxDI.find<_Counter>().value, 5);
    });

    test('put with name', () {
      RxDI.put(_Counter(), name: 'a');
      RxDI.put(_Counter(), name: 'b');

      final a = RxDI.find<_Counter>(name: 'a');
      final b = RxDI.find<_Counter>(name: 'b');
      expect(identical(a, b), isFalse);

      a.value = 1;
      expect(b.value, 0);
    });

    test('lazyPut creates on first find', () {
      var created = 0;
      RxDI.lazyPut<_Counter>(() {
        created++;
        return _Counter();
      });

      expect(created, 0);
      expect(RxDI.isRegistered<_Counter>(), isTrue);

      final c1 = RxDI.find<_Counter>();
      expect(created, 1);
      final c2 = RxDI.find<_Counter>();
      expect(created, 1);
      expect(identical(c1, c2), isTrue);
    });

    test('find throws when not registered', () {
      expect(
        () => RxDI.find<_Counter>(),
        throwsA(isA<RxDINotFoundException>()),
      );
    });

    test('findOrNull returns null when not registered', () {
      expect(RxDI.findOrNull<_Counter>(), isNull);
    });

    test('isRegistered', () {
      expect(RxDI.isRegistered<_Counter>(), isFalse);
      RxDI.put(_Counter());
      expect(RxDI.isRegistered<_Counter>(), isTrue);
    });

    test('delete removes and disposes Disposable', () {
      final svc = _DisposableService();
      RxDI.put(svc);
      expect(RxDI.isRegistered<_DisposableService>(), isTrue);

      RxDI.delete<_DisposableService>();
      expect(RxDI.isRegistered<_DisposableService>(), isFalse);
      expect(svc.disposed, isTrue);
    });

    test('delete non-Disposable just removes', () {
      RxDI.put(_Counter());
      RxDI.delete<_Counter>();
      expect(RxDI.isRegistered<_Counter>(), isFalse);
    });

    test('reset clears all', () {
      RxDI.put(_Counter());
      RxDI.lazyPut<String>(() => 'x');
      RxDI.reset();
      expect(RxDI.isRegistered<_Counter>(), isFalse);
      expect(RxDI.isRegistered<String>(), isFalse);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

class _TrackingState extends RxState<int> {
  _TrackingState(super.value);

  final Set<void Function(dynamic)> activeListeners = {};

  @override
  void addListener(void Function(dynamic) listener) {
    super.addListener(listener);
    if (!isDisposed) activeListeners.add(listener);
  }

  @override
  void removeListener(void Function(dynamic) listener) {
    super.removeListener(listener);
    activeListeners.remove(listener);
  }
}

Future<void> _tick() =>
    Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  group('disposal during reactive evaluation', () {
    test('effect does not restore dependencies after disposing itself',
        () async {
      final source = _TrackingState(0);
      final secondary = _TrackingState(0);
      var disposeOnNextRun = false;
      late void Function() stop;

      stop = effect(() {
        source.value;
        if (disposeOnNextRun) {
          stop();
          secondary.value;
        }
      });

      expect(source.activeListeners, hasLength(1));

      disposeOnNextRun = true;
      source.value = 1;
      await _tick();

      expect(source.activeListeners, isEmpty);
      expect(secondary.activeListeners, isEmpty);
    });

    test('computed does not restore dependencies after disposing itself', () {
      final source = _TrackingState(0);
      final secondary = _TrackingState(0);
      var disposeOnNextRun = false;
      late RxComputed<int> derived;

      derived = computed(() {
        final value = source.value;
        if (disposeOnNextRun) {
          derived.dispose();
          return value + secondary.value;
        }
        return value;
      });

      expect(source.activeListeners, hasLength(1));

      disposeOnNextRun = true;
      source.value = 1;

      expect(derived.isDisposed, isTrue);
      expect(source.activeListeners, isEmpty);
      expect(secondary.activeListeners, isEmpty);
    });
  });
}

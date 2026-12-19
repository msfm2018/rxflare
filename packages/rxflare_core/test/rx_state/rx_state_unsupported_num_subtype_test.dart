import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

// A num subtype lets the test exercise RxState's deliberately unsupported
// automatic conversion path (T is neither int, double, nor plain num).
class _CustomNum implements num {
  _CustomNum(this.value);

  final double value;

  @override
  num operator +(num other) => value + other;
  @override
  num operator -(num other) => value - other;
  @override
  num operator *(num other) => value * other;
  @override
  num operator %(num other) => value % other;
  @override
  double operator /(num other) => value / other;
  @override
  int operator ~/(num other) => value ~/ other;
  @override
  num operator -() => -value;
  @override
  num abs() => value.abs();
  @override
  num get sign => value.sign;
  @override
  int round() => value.round();
  @override
  int floor() => value.floor();
  @override
  int ceil() => value.ceil();
  @override
  int truncate() => value.truncate();
  @override
  double roundToDouble() => value.roundToDouble();
  @override
  double floorToDouble() => value.floorToDouble();
  @override
  double ceilToDouble() => value.ceilToDouble();
  @override
  double truncateToDouble() => value.truncateToDouble();
  @override
  bool get isNaN => value.isNaN;
  @override
  bool get isNegative => value.isNegative;
  @override
  bool get isInfinite => value.isInfinite;
  @override
  bool get isFinite => value.isFinite;
  @override
  int toInt() => value.toInt();
  @override
  double toDouble() => value;
  @override
  num clamp(num lowerLimit, num upperLimit) =>
      value.clamp(lowerLimit, upperLimit);
  @override
  num remainder(num other) => value.remainder(other);
  @override
  String toStringAsFixed(int fractionDigits) =>
      value.toStringAsFixed(fractionDigits);
  @override
  String toStringAsExponential([int? fractionDigits]) =>
      value.toStringAsExponential(fractionDigits);
  @override
  String toStringAsPrecision(int precision) =>
      value.toStringAsPrecision(precision);
  @override
  int compareTo(num other) => value.compareTo(other);
  @override
  String toString() => '_CustomNum($value)';
}

class _ExposedState<T> extends RxState<T> {
  _ExposedState(super.value);

  void updateDynamic(dynamic value) => update(value);
}

void main() {
  test('unsupported num subtype is rejected without changing state', () {
    final original = _CustomNum(1.5);
    final state = _ExposedState<_CustomNum>(original);

    state.updateDynamic(2.5);

    expect(identical(state.value, original), isTrue);
    expect(state.value.value, 1.5);
    state.dispose();
  });
}

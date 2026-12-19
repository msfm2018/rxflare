import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  test('default map copier rejects a non-string-key map without mutation', () {
    final original = <int, String>{1: 'one'};
    final state = RxState<Map<int, String>>(original);

    expect(
      () => state.updateField(1, 'updated'),
      throwsA(isA<UnsupportedError>()),
    );
    expect(identical(state.value, original), isTrue);
    expect(state.value, {1: 'one'});

    state.dispose();
  });
}

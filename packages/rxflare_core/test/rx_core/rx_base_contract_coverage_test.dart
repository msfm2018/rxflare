import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

void main() {
  group('Rx base contracts', () {
    test('RxContext collects state and field dependencies', () {
      final context = RxContext();
      final state = RxState<int>(1);

      expect(context.states, isEmpty);
      expect(context.fields, isEmpty);

      context.states.add(state);
      context.fields[state] = {'name', 0};

      expect(context.states, contains(state));
      expect(context.fields[state], {'name', 0});
    });

    test('RxKey equality, hashCode and string representation', () {
      const key = RxKey(String, 'service');
      const sameKey = RxKey(String, 'service');
      const otherName = RxKey(String, 'repository');
      const otherType = RxKey(int, 'service');
      const unnamed = RxKey(int, null);

      expect(key, sameKey);
      expect(key.hashCode, sameKey.hashCode);
      expect(key, isNot(otherName));
      expect(key, isNot(otherType));
      expect(key == Object(), isFalse);
      expect(unnamed.toString(), 'RxKey<int>(null)');
      expect(key.toString(), 'RxKey<String>(service)');
    });
  });
}

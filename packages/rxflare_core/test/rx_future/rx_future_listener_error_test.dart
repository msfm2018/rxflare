import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxflare_core/rxflare_core.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('RxFuture listener error isolation', () {
    test('a throwing success listener does not turn success into a soft error',
        () async {
      final future = RxFuture<int>(
        (_) async => 42,
        skipInitialRequest: true,
      );
      var thrown = false;

      future.bind((snapshot) {
        if (!thrown &&
            snapshot.connectionState == ConnectionState.done &&
            snapshot.hasData) {
          thrown = true;
          throw StateError('success listener failed');
        }
      });

      future.refresh(force: true);
      await _flush();

      expect(thrown, isTrue);
      expect(future.hasData, isTrue);
      expect(future.data, 42);
      expect(future.hasError, isFalse);
      expect(future.hasSoftError, isFalse,
          reason: 'listener failures are not loader failures');
      expect(future.isRequesting, isFalse);
      future.dispose();
    });
  });
}

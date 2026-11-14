import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/sync/retryable_initialization.dart';

void main() {
  test('يعيد التهيئة بعد failure ولا يعيد التهيئة بعد النجاح', () async {
    var attempts = 0;
    final initialization = RetryableInitialization(() async {
      attempts++;
      if (attempts == 1) throw StateError('initialization failed');
    });

    await expectLater(initialization.run(), throwsStateError);
    await initialization.run();
    await initialization.run();

    expect(attempts, 2);
  });

  test('يجمع طلبات التهيئة المتزامنة في المحاولة نفسها', () async {
    final allowInitialization = Completer<void>();
    var attempts = 0;
    final initialization = RetryableInitialization(() async {
      attempts++;
      await allowInitialization.future;
    });

    final first = initialization.run();
    final second = initialization.run();
    expect(attempts, 1);
    allowInitialization.complete();
    await Future.wait([first, second]);

    expect(attempts, 1);
  });
}

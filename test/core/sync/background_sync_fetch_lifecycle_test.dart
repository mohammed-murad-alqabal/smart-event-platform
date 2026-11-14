import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/sync/background_sync_fetch_lifecycle.dart';

void main() {
  test('timeout يوقف الطلب التالي وينهي callback مرة واحدة', () async {
    final lifecycle = BackgroundSyncFetchLifecycle();
    final requestStarted = Completer<void>();
    final finishCalls = <String>[];
    final currentRequest = Completer<void>();
    var startedRequests = 0;

    final run = lifecycle.run(
      taskId: 'com.transistorsoft.fetch',
      work: (shouldContinue) async {
        if (!await shouldContinue()) return;
        startedRequests++;
        requestStarted.complete();
        await currentRequest.future;
        if (!await shouldContinue()) return;
        startedRequests++;
      },
      finish: finishCalls.add,
    );
    await requestStarted.future;

    lifecycle.timeout(
      taskId: 'com.transistorsoft.fetch',
      finish: finishCalls.add,
    );
    expect(finishCalls, ['com.transistorsoft.fetch']);
    currentRequest.complete();
    await run;

    expect(startedRequests, 1);
    expect(finishCalls, ['com.transistorsoft.fetch']);
  });

  test('يسمح بتشغيل callback جديد عند إعادة استخدام taskId', () async {
    final lifecycle = BackgroundSyncFetchLifecycle();
    final finishCalls = <String>[];
    var workRuns = 0;

    Future<void> runOnce() => lifecycle.run(
      taskId: 'com.transistorsoft.fetch',
      work: (shouldContinue) async {
        if (await shouldContinue()) workRuns++;
      },
      finish: finishCalls.add,
    );

    await runOnce();
    await runOnce();

    expect(workRuns, 2);
    expect(finishCalls, [
      'com.transistorsoft.fetch',
      'com.transistorsoft.fetch',
    ]);
  });

  test('timeout قبل بدء Dart callback يمنع العمل عند وصوله لاحقاً', () async {
    final lifecycle = BackgroundSyncFetchLifecycle();
    final finishCalls = <String>[];
    var workRuns = 0;
    const taskId = 'com.transistorsoft.fetch';

    lifecycle.timeout(taskId: taskId, finish: finishCalls.add);
    await lifecycle.run(
      taskId: taskId,
      work: (shouldContinue) async {
        if (await shouldContinue()) workRuns++;
      },
      finish: finishCalls.add,
    );

    expect(workRuns, 0);
    expect(finishCalls, [taskId]);
  });
}

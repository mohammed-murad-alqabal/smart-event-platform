import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/sync/sync_recovery_coordinator.dart';

void main() {
  test('لا يستعيد تلقائياً بلا موافقة حتى عند توفر الشبكة', () async {
    final changes = StreamController<List<ConnectivityResult>>.broadcast();
    var allowed = false;
    var syncCount = 0;
    final coordinator = SyncRecoveryCoordinator(
      connectivityChanges: changes.stream,
      checkConnectivity: () async => [ConnectivityResult.wifi],
      hasRecoveryConsent: () async => allowed,
      synchronize: () async {
        syncCount++;
      },
    );

    await coordinator.start();
    expect(syncCount, 0);

    allowed = true;
    changes.add([ConnectivityResult.none]);
    await Future<void>.delayed(Duration.zero);
    expect(syncCount, 0);

    changes.add([ConnectivityResult.wifi]);
    await Future<void>.delayed(Duration.zero);
    expect(syncCount, 1);

    await coordinator.dispose();
    await changes.close();
  });

  test('يجمع إشعارات الشبكة أثناء محاولة الاسترداد الواحدة', () async {
    final changes = StreamController<List<ConnectivityResult>>.broadcast();
    final syncStarted = Completer<void>();
    final finishSync = Completer<void>();
    var syncCount = 0;
    final coordinator = SyncRecoveryCoordinator(
      connectivityChanges: changes.stream,
      checkConnectivity: () async => [ConnectivityResult.wifi],
      hasRecoveryConsent: () async => true,
      synchronize: () async {
        syncCount++;
        if (!syncStarted.isCompleted) syncStarted.complete();
        await finishSync.future;
      },
    );

    final initialAttempt = coordinator.start();
    await syncStarted.future;
    changes.add([ConnectivityResult.mobile]);
    changes.add([ConnectivityResult.wifi]);
    await Future<void>.delayed(Duration.zero);
    expect(syncCount, 1);

    finishSync.complete();
    await initialAttempt;
    await coordinator.dispose();
    await changes.close();
  });
}

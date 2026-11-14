import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../lib/core/database/sqflite_local_database.dart';
import '../../../lib/core/sync/sync_manager.dart';
import '../../../lib/core/sync/sync_operation.dart';
import '../../../lib/core/sync/sync_queue_repository.dart';
import '../../helpers/database_test_support.dart';

final class _RecordingRemote implements RemoteSyncAdapter {
  final List<SyncOperation> pushed = [];

  @override
  Future<void> push(SyncOperation operation) async {
    pushed.add(operation);
  }
}

final class _BlockingRemote implements RemoteSyncAdapter {
  final pushStarted = Completer<void>();
  final allowPushToFinish = Completer<void>();
  final List<SyncOperation> pushed = [];

  @override
  Future<void> push(SyncOperation operation) async {
    pushed.add(operation);
    if (pushed.length == 1) {
      pushStarted.complete();
      await allowPushToFinish.future;
    }
  }
}

void main() {
  test('SQLite lease يمنع SyncManager ثانياً من دفع outbox بالتوازي', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final directory = await Directory.systemTemp.createTemp(
      'sync-manager-lease-',
    );
    final databasePath = path.join(directory.path, 'shared.sqlite');
    final foregroundDatabase = SqfliteLocalDatabase.testing(
      databasePath: databasePath,
      singleInstance: false,
    );
    final backgroundDatabase = SqfliteLocalDatabase.testing(
      databasePath: databasePath,
      singleInstance: false,
    );
    await foregroundDatabase.open();
    await backgroundDatabase.open();
    addTearDown(() async {
      await backgroundDatabase.close();
      await foregroundDatabase.close();
      await directory.delete(recursive: true);
    });

    final foregroundQueue = SyncQueueRepository(foregroundDatabase);
    final backgroundQueue = SyncQueueRepository(backgroundDatabase);
    await foregroundQueue.enqueue(
      ownerUid: 'firebase-a',
      entityType: 'event',
      entityId: 'event-a',
      operation: SyncOperationType.create,
      payload: {'id': 'event-a', 'organizer_id': 'firebase-a'},
    );
    final foregroundRemote = _BlockingRemote();
    final backgroundRemote = _RecordingRemote();
    final foregroundManager = SyncManager(
      foregroundQueue,
      remote: foregroundRemote,
      leaseDuration: const Duration(seconds: 1),
      leaseRefreshInterval: const Duration(milliseconds: 100),
    );
    final backgroundManager = SyncManager(
      backgroundQueue,
      remote: backgroundRemote,
    );

    final foregroundRun = foregroundManager.synchronize(ownerUid: 'firebase-a');
    await foregroundRemote.pushStarted.future;
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final overlappingRun = await backgroundManager.synchronize(
      ownerUid: 'firebase-a',
    );

    expect(overlappingRun.availability, SyncAvailability.syncing);
    expect(overlappingRun.pendingCount, 1);
    expect(backgroundRemote.pushed, isEmpty);

    foregroundRemote.allowPushToFinish.complete();
    final completed = await foregroundRun;
    expect(completed.pendingCount, 0);
    expect(foregroundRemote.pushed, hasLength(1));
    expect(await foregroundQueue.pendingCount(ownerUid: 'firebase-a'), 0);
  });

  test(
    'يعيد العملية غير المرسلة إلى pending عند سحب الموافقة قبل push',
    () async {
      final database = await openTestDatabase();
      final queue = SyncQueueRepository(database);
      await queue.enqueue(
        ownerUid: 'firebase-a',
        entityType: 'event',
        entityId: 'event-a',
        operation: SyncOperationType.create,
        payload: {'id': 'event-a', 'organizer_id': 'firebase-a'},
      );
      final remote = _RecordingRemote();
      var checks = 0;
      final manager = SyncManager(queue, remote: remote);

      final result = await manager.synchronize(
        ownerUid: 'firebase-a',
        shouldContinue: () async => ++checks < 4,
      );

      expect(checks, 4);
      expect(remote.pushed, isEmpty);
      expect(result.pendingCount, 1);
      final pending = await queue.pending(ownerUid: 'firebase-a');
      expect(pending.single.status, SyncOperationStatus.pending);
      expect(pending.single.attempts, 0);
    },
  );

  test(
    'يكمل الطلب البعيد الجاري فقط ثم يوقف بقية pushes عند سحب الموافقة',
    () async {
      final database = await openTestDatabase();
      final queue = SyncQueueRepository(database);
      for (final id in ['event-a', 'event-b']) {
        await queue.enqueue(
          ownerUid: 'firebase-a',
          entityType: 'event',
          entityId: id,
          operation: SyncOperationType.create,
          payload: {'id': id, 'organizer_id': 'firebase-a'},
        );
      }
      final remote = _BlockingRemote();
      var allowed = true;
      final manager = SyncManager(queue, remote: remote);

      final run = manager.synchronize(
        ownerUid: 'firebase-a',
        shouldContinue: () async => allowed,
      );
      await remote.pushStarted.future;
      allowed = false;
      remote.allowPushToFinish.complete();
      final result = await run;

      expect(remote.pushed, hasLength(1));
      expect(result.pendingCount, 1);
      expect(await queue.pendingCount(ownerUid: 'firebase-a'), 1);
    },
  );
}

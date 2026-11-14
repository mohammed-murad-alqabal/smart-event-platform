import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../lib/core/database/sqflite_local_database.dart';
import '../../../lib/core/sync/sync_queue_repository.dart';

void main() {
  test(
    'ينجح استحواذ lease واحد فقط عند تنافس اتصالَي SQLite مستقلين',
    () async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final directory = await Directory.systemTemp.createTemp(
        'sync-lease-race-',
      );
      final databasePath = path.join(directory.path, 'shared.sqlite');
      final firstDatabase = SqfliteLocalDatabase.testing(
        databasePath: databasePath,
        singleInstance: false,
      );
      final secondDatabase = SqfliteLocalDatabase.testing(
        databasePath: databasePath,
        singleInstance: false,
      );
      await firstDatabase.open();
      await secondDatabase.open();
      addTearDown(() async {
        await secondDatabase.close();
        await firstDatabase.close();
        await directory.delete(recursive: true);
      });

      final firstQueue = SyncQueueRepository(firstDatabase);
      final secondQueue = SyncQueueRepository(secondDatabase);
      final now = DateTime.now().toUtc();
      final results = await Future.wait([
        firstQueue.tryAcquireSyncLease(
          ownerUid: 'firebase-race',
          leaseToken: 'first-connection',
          now: now,
        ),
        secondQueue.tryAcquireSyncLease(
          ownerUid: 'firebase-race',
          leaseToken: 'second-connection',
          now: now,
        ),
      ]);

      expect(results.where((acquired) => acquired), hasLength(1));
      final winnerQueue = results.first ? firstQueue : secondQueue;
      final winnerToken = results.first
          ? 'first-connection'
          : 'second-connection';
      expect(
        await winnerQueue.releaseSyncLease(
          ownerUid: 'firebase-race',
          leaseToken: winnerToken,
        ),
        isTrue,
      );
    },
  );
}

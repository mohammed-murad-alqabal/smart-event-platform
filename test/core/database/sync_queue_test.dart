import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/sync/sync_operation.dart';
import '../../../lib/core/sync/sync_queue_repository.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يحفظ العملية المحلية ويعيد عداد العمليات المعلقة', () async {
    final database = await openTestDatabase();
    final queue = SyncQueueRepository(database);

    await queue.enqueue(
      ownerUid: 'participant-1',
      entityType: 'ticket',
      entityId: 'ticket-1',
      operation: SyncOperationType.create,
      payload: {'id': 'ticket-1'},
    );

    expect(await queue.pendingCount(), 1);
    final pending = await queue.pending();
    expect(pending.single.entityId, 'ticket-1');
    expect(pending.single.status, SyncOperationStatus.pending);

    await queue.markInFlight(pending.single.id, 1);
    expect((await queue.pending()).single.status, SyncOperationStatus.inFlight);
    await queue.markFailed(pending.single.id, 'لا يوجد اتصال');
    expect((await queue.pending()).single.status, SyncOperationStatus.failed);
    await queue.markCompleted(pending.single.id);
    expect(await queue.pendingCount(), 0);
  });

  test('يعزل العمليات حسب مالكها ولا يخلط حسابات الجهاز', () async {
    final database = await openTestDatabase();
    final queue = SyncQueueRepository(database);

    await queue.enqueue(
      ownerUid: 'participant-1',
      entityType: 'saved_session',
      entityId: 'saved-1',
      operation: SyncOperationType.create,
      payload: {'id': 'saved-1', 'user_id': 'participant-1'},
    );
    await queue.enqueue(
      ownerUid: 'participant-2',
      entityType: 'saved_session',
      entityId: 'saved-2',
      operation: SyncOperationType.create,
      payload: {'id': 'saved-2', 'user_id': 'participant-2'},
    );

    expect(await queue.pendingCount(ownerUid: 'participant-1'), 1);
    expect(
      (await queue.pending(ownerUid: 'participant-1'))
          .map((operation) => operation.entityId),
      ['saved-1'],
    );
  });

  test('يحفظ revision المحلي في sync_metadata مع outbox لكل كيان', () async {
    final database = await openTestDatabase();
    final queue = SyncQueueRepository(database);

    await queue.enqueue(
      ownerUid: 'participant-1',
      entityType: 'contact',
      entityId: 'contact-1',
      operation: SyncOperationType.update,
      payload: {'id': 'contact-1', 'owner_id': 'participant-1', 'name': 'محدث'},
    );

    final rows = await database.query(
      DatabaseConstants.syncMetadata,
      where: 'key = ?',
      whereArgs: ['entity-state:contact:contact-1'],
      limit: 1,
    );
    final state = jsonDecode(rows.single['value']! as String) as Map;
    expect(state['operation'], 'update');
    expect(state['deleted'], false);
    expect(state['updated_at'], isA<String>());
    expect(state['sync_id'], isA<String>());
    expect((state['payload'] as Map)['owner_uid'], 'participant-1');
  });
}

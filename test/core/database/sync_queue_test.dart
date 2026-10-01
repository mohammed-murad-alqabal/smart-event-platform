import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/sync/sync_operation.dart';
import '../../../lib/core/sync/sync_queue_repository.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يحفظ العملية المحلية ويعيد عداد العمليات المعلقة', () async {
    final database = await openTestDatabase();
    final queue = SyncQueueRepository(database);

    await queue.enqueue(entityType: 'ticket', entityId: 'ticket-1', operation: SyncOperationType.create, payload: {'id': 'ticket-1'});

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
}

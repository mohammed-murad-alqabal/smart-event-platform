import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/cloud/cloud_outbox_service.dart';
import '../../../lib/core/database/database_constants.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يتحفظ outbox عمليات المزامنة ويصنفها دون إنشاء Firebase app', () async {
    final database = await openTestDatabase();
    final outbox = CloudOutboxService(database);

    await outbox.enqueue(
      entityType: 'public_event',
      entityId: 'event-cloud-1',
      operation: 'update',
      payload: const {'title': 'فعالية سحابية', 'isPublished': true},
    );

    final rows = await database.query(
      DatabaseConstants.syncOperations,
      where: 'status = ?',
      whereArgs: const ['pending'],
    );
    expect(rows, hasLength(1));
    expect(rows.single['entity_type'], 'public_event');
    expect(rows.single['entity_id'], 'event-cloud-1');
    expect(await outbox.drain(uid: 'uid-test'), 0);
  });
}

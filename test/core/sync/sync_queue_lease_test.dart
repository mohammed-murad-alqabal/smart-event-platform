import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/sync/sync_queue_repository.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يرفض تشغيل UID ثانياً ويقيّد التجديد والإفراج برمز المالك', () async {
    final database = await openTestDatabase();
    final queue = SyncQueueRepository(database);
    final now = DateTime.utc(2026, 11, 14, 12);

    expect(
      await queue.tryAcquireSyncLease(
        ownerUid: 'firebase-a',
        leaseToken: 'run-one',
        now: now,
        duration: const Duration(minutes: 10),
      ),
      isTrue,
    );
    expect(
      await queue.tryAcquireSyncLease(
        ownerUid: 'firebase-a',
        leaseToken: 'run-two',
        now: now.add(const Duration(minutes: 1)),
      ),
      isFalse,
    );
    expect(
      await queue.renewSyncLease(
        ownerUid: 'firebase-a',
        leaseToken: 'run-two',
        now: now.add(const Duration(minutes: 1)),
      ),
      isFalse,
    );
    expect(
      await queue.renewSyncLease(
        ownerUid: 'firebase-a',
        leaseToken: 'run-one',
        now: now.add(const Duration(minutes: 1)),
        duration: const Duration(minutes: 10),
      ),
      isTrue,
    );
    expect(
      await queue.releaseSyncLease(
        ownerUid: 'firebase-a',
        leaseToken: 'run-two',
      ),
      isFalse,
    );
    expect(
      await queue.releaseSyncLease(
        ownerUid: 'firebase-a',
        leaseToken: 'run-one',
      ),
      isTrue,
    );
    expect(
      await queue.tryAcquireSyncLease(
        ownerUid: 'firebase-a',
        leaseToken: 'run-two',
        now: now.add(const Duration(minutes: 2)),
      ),
      isTrue,
    );
  });

  test(
    'يعيد امتلاك lease منتهٍ ولا يسمح للمالك القديم بتحرير الجديد',
    () async {
      final database = await openTestDatabase();
      final queue = SyncQueueRepository(database);
      final now = DateTime.utc(2026, 11, 14, 13);

      expect(
        await queue.tryAcquireSyncLease(
          ownerUid: 'firebase-a',
          leaseToken: 'stale-run',
          now: now,
          duration: const Duration(minutes: 2),
        ),
        isTrue,
      );
      expect(
        await queue.tryAcquireSyncLease(
          ownerUid: 'firebase-a',
          leaseToken: 'recovery-run',
          now: now.add(const Duration(minutes: 2, seconds: 1)),
        ),
        isTrue,
      );
      expect(
        await queue.releaseSyncLease(
          ownerUid: 'firebase-a',
          leaseToken: 'stale-run',
        ),
        isFalse,
      );
      expect(
        await queue.tryAcquireSyncLease(
          ownerUid: 'firebase-a',
          leaseToken: 'third-run',
          now: now.add(const Duration(minutes: 3)),
        ),
        isFalse,
      );
      expect(
        await queue.releaseSyncLease(
          ownerUid: 'firebase-a',
          leaseToken: 'recovery-run',
        ),
        isTrue,
      );
    },
  );

  test('يعزل leases بين UID مختلفين داخل قاعدة اختبار مشتركة', () async {
    final database = await openTestDatabase();
    final queue = SyncQueueRepository(database);
    final now = DateTime.utc(2026, 11, 14, 14);

    expect(
      await queue.tryAcquireSyncLease(
        ownerUid: 'firebase-a',
        leaseToken: 'run-a',
        now: now,
      ),
      isTrue,
    );
    expect(
      await queue.tryAcquireSyncLease(
        ownerUid: 'firebase-b',
        leaseToken: 'run-b',
        now: now,
      ),
      isTrue,
    );
  });
}
